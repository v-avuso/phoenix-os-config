#!/usr/bin/env bash
# Restore a monitor's configured refresh rate after resume or hotplug.
# Usage: refresh-guard OUTPUT WIDTHxHEIGHT@HZ
# Watches Hyprland monitoradded events and logind resume signals; logs one
# line per resume/hotplug and per corrective attempt.
set -u

output=$1 mode=$2
resolution=${mode%@*}
target=${mode#*@}
# Hyprland skips a rule equal to the active one, so retries alternate with a
# refresh 0.01 Hz lower: still closest to the same DRM mode, but a hard rule
# mismatch that forces a full mode test.
alternate=$(awk -v r="$target" 'BEGIN { printf "%.2f", r - 0.01 }')
next_refresh=$alternate
delays=(3 6 12 24 48 96 192)

state() {
    hyprctl monitors -j 2>/dev/null | jq -r --arg o "$output" --arg m "$resolution@$target" '
        (.[] | select(.name == $o) |
          "\(.refreshRate) \(any(.availableModes[]; startswith($m)))") // "absent"'
}

below_target() {
    awk -v r="$1" -v t="$target" 'BEGIN { exit !(r < t - 1) }'
}

apply_rule() {
    local lua
    # hl.monitor merges into the existing rule, keeping position and scale.
    lua=$(printf 'hl.monitor({ output = "%s", mode = "%s@%s" })' "$output" "$resolution" "$next_refresh")
    if ! hyprctl eval "$lua" >/dev/null; then
        echo "hyprctl eval rejected the monitor rule"
        return 1
    fi
    if [ "$next_refresh" = "$alternate" ]; then next_refresh=$target; else next_refresh=$alternate; fi
}

check() {
    local reason=$1 current listed attempt=0
    read -r current listed <<<"$(state)"; current=${current:-absent}
    echo "$reason: $output at ${current} Hz (target mode listed: ${listed:-n/a})"
    [ "$current" = absent ] && return 0
    below_target "$current" || return 0
    for delay in "${delays[@]}"; do
        attempt=$((attempt + 1))
        echo "reapplying $output rule (attempt $attempt/${#delays[@]})"
        apply_rule || return 0
        sleep "$delay"
        read -r current listed <<<"$(state)"; current=${current:-absent}
        [ "$current" = absent ] && { echo "$output disconnected; waiting for hotplug"; return 0; }
        if ! below_target "$current"; then
            echo "restored $output to ${current} Hz after $attempt attempt(s)"
            return 0
        fi
        echo "$output still at ${current} Hz (target mode listed: $listed)"
    done
    echo "gave up: $output remains at ${current} Hz; power-cycle the monitor"
}

events() {
    socat -u "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock" - &
    local hyprland=$!
    gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1 &
    wait -n || true
    echo "event source exited" >&2
    # Not `kill 0`: systemd counts a guard ended by SIGTERM as stopped, not failed.
    kill "$hyprland" "$!" 2>/dev/null || true
}

check startup
events | while read -r line; do
    case $line in
        "monitoradded>>$output") sleep 3; check hotplug ;;
        *"PrepareForSleep (false,)"*) sleep 10; check resume ;;
    esac
done
exit 1
