#!/usr/bin/env bash
# Live-session check: a window moved right after it was snapshotted must not
# stay listed in its old workspace. Usage: run.sh [quickshell-binary]
# Briefly opens a foot window on the focused workspace, then moves it between
# two empty, hidden workspaces (PROBE_WS_A/PROBE_WS_B, default 10 and 15).
set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
qs=${1:-}
if [[ -z $qs ]]; then
  shell=$(readlink -f "$(command -v caelestia-shell)")
  qs=$(nix-store -qR "$shell" | grep -m1 -- '-quickshell-wrapped-')/bin/quickshell
fi
export PROBE_WS_A=${PROBE_WS_A:-10} PROBE_WS_B=${PROBE_WS_B:-15}

for ws in "$PROBE_WS_A" "$PROBE_WS_B"; do
  hyprctl workspaces -j | jq -e --arg ws "$ws" 'all(.[]; .name != $ws or .windows == 0)' >/dev/null ||
    { echo "workspace $ws is not empty" >&2; exit 2; }
  hyprctl monitors -j | jq -e --arg ws "$ws" 'all(.[]; .activeWorkspace.name != $ws)' >/dev/null ||
    { echo "workspace $ws is visible" >&2; exit 2; }
done

unit=phoenix-qs-probe-$$
systemd-run --user --quiet --unit="$unit" --collect foot --app-id phoenix-qs-probe sleep 120
trap 'systemctl --user stop "$unit" 2>/dev/null || true' EXIT
for _ in $(seq 100); do
  PROBE_ADDRESS=$(hyprctl clients -j | jq -r '.[] | select(.class == "phoenix-qs-probe") | .address')
  [[ -n $PROBE_ADDRESS ]] && break
  sleep 0.05
done
[[ -n $PROBE_ADDRESS ]] || { echo "probe window did not map" >&2; exit 2; }
hyprctl dispatch "hl.dsp.window.move({ workspace = \"$PROBE_WS_A\", follow = false, window = \"address:$PROBE_ADDRESS\" })" >/dev/null
export PROBE_ADDRESS

timeout 30 "$qs" -p "$here/probe.qml" 2>&1 | grep -aE 'LEAK|RESULT' | sed 's/.*\(LEAK\|RESULT\)/\1/'
exit "${PIPESTATUS[0]}"
