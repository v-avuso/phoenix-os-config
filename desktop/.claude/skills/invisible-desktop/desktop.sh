#!/usr/bin/env bash
# Hyprland in a sandbox without a screen. See SKILL.md.
set -euo pipefail
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
dir="${INVISIBLE_DESKTOP_DIR:-${XDG_RUNTIME_DIR:-/tmp}/invisible-desktop}"
flake="$root#nixosConfigurations.phoenix.config"

sandbox() {
  local gpu path
  gpu="$(grep -l 0x1002 /sys/class/drm/renderD*/device/vendor | head -1 | cut -d/ -f5)"
  path="$(cat "$dir/path")"
  bwrap --ro-bind /nix /nix --ro-bind /etc /etc --ro-bind /sys /sys --proc /proc --dev /dev \
    --ro-bind /run/current-system /run/current-system --ro-bind /run/opengl-driver /run/opengl-driver \
    --ro-bind /bin/sh /bin/sh --dev-bind "/dev/dri/$gpu" "/dev/dri/$gpu" --tmpfs /tmp \
    --bind "$dir/home" "$HOME" --bind "$dir/run" /run/user/1000 --bind "$dir" /box \
    --unshare-net --clearenv --setenv HOME "$HOME" --setenv XDG_RUNTIME_DIR /run/user/1000 \
    --setenv PATH "/box/bin:$path:/run/current-system/sw/bin" --setenv LIBSEAT_BACKEND none \
    --setenv WLR_BACKENDS headless --setenv WLR_LIBINPUT_NO_DEVICES 1 --setenv WLR_RENDERER gles2 \
    --setenv WLR_RENDER_DRM_DEVICE "/dev/dri/$gpu" --setenv HYPRLAND_NO_CRASHREPORTER 1 \
    --setenv __EGL_VENDOR_LIBRARY_FILENAMES /run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json \
    --setenv GBM_BACKENDS_PATH /run/opengl-driver/lib/gbm "$@"
}
inside() {
  sandbox env WAYLAND_DISPLAY=wayland-1 \
    HYPRLAND_INSTANCE_SIGNATURE="$(basename "$dir"/run/hypr/*)" "$@"
}
lua() {
  local answer
  answer="$(inside hyprctl eval "$1")"
  [ "$answer" = ok ] || { echo "$answer" >&2; return 1; }
}

case "${1:-}" in
  start)
    [ ! -e "$dir/pid" ] || { echo "already running, stop it first" >&2; exit 1; }
    mkdir -p "$dir"/{home/.config,run,bin}
    chmod 700 "$dir/run"
    files="$(nix build --no-link --print-out-paths --no-write-lock-file "$flake.home-manager.users.$USER.home-files")"
    hyprland="$(nix build --no-link --print-out-paths --no-write-lock-file "$flake.programs.hyprland.package" | head -1)"
    nix shell --inputs-from "$root" nixpkgs#{labwc,foot,grim,wtype,wlrctl,strace,fuzzel} \
      -c printenv PATH | tr : "\n" | grep "^/nix/store" | paste -sd: > "$dir/path"
    sed -i "s|^|$hyprland/bin:|" "$dir/path"
    cp -rL --no-preserve=mode "$files/.config/hypr" "$files/.config/caelestia" "$dir/home/.config/"
    : > "$dir/home/.config/hypr/hyprland/execs.lua"
    sed -i '1i BINDS = {}; do local bind = hl.bind; hl.bind = function(k, a, f) BINDS[k] = a; return bind(k, a, f) end end\nfunction press(k) local a = assert(BINDS[k], "unbound: " .. k); if type(a) == "function" then a() else hl.dispatch(a) end end' \
      "$dir/home/.config/hypr/hyprland.lua"
    # shellcheck disable=SC2016 # expanded by the inner shell
    echo 'Hyprland > /box/hyprland.log 2>&1; kill $PPID' > "$dir/inner.sh"
    sandbox --unshare-pid --json-status-fd 3 labwc -S 'sh /box/inner.sh' > "$dir/labwc.log" 2>&1 3> "$dir/status" &
    disown
    for _ in {1..50}; do
      inside hyprctl -j monitors 2> /dev/null | grep -q name && break
      sleep 0.2
    done
    # The sandbox's own init, which ends everything in it. Other sandboxes may run beside it.
    jq -r '."child-pid" // empty' "$dir/status" > "$dir/pid"
    nix eval --json --no-write-lock-file "$flake.phoenix.host.monitors" | jq -r '.[].output' |
      while read -r output; do inside hyprctl output create headless "$output" < /dev/null > /dev/null; done
    inside hyprctl output remove WAYLAND-1 > /dev/null
    inside hyprctl configerrors
    ;;
  window) lua "hl.dispatch(hl.dsp.exec_cmd([[foot -a '$3' -T '${4:-$3}' sleep infinity]], { workspace = '$2 silent' }))"; sleep 0.5 ;;
  press) lua "press([[$2]])"; sleep 0.8 ;;
  at)
    lua "local w = hl.get_workspace('$2'); local m = assert(w and w.monitor); hl.dispatch(hl.dsp.cursor.move({ x = m.x + 1200, y = m.y + 675 })); hl.dispatch(hl.dsp.focus({ workspace = '$2' }))"
    sleep 0.4
    ;;
  state)
    inside hyprctl clients -j | jq -r 'sort_by(.class)[] | "\(.class) [\(.title)] workspace=\(.workspace.name) monitor=\(.monitor) tags=\(.tags | join(",")) \(.at) \(.size)"'
    inside hyprctl monitors -j | jq -r '.[] | "\(.name) workspace=\(.activeWorkspace.name) overlay=\(.specialWorkspace.name) focused=\(.focused)"'
    inside hyprctl activewindow | head -1
    ;;
  shell)
    config="$flake.home-manager.users.$USER"
    package="$(nix build --no-link --print-out-paths --no-write-lock-file "$config.programs.caelestia.package" | head -1)"
    settings="$(nix build --no-link --print-out-paths --no-write-lock-file "$config.phoenix.mutableSettings.files.\"caelestia/shell.json\".source")"
    cp --no-preserve=mode "$settings" "$dir/home/.config/caelestia/shell.json"
    export -f inside sandbox
    export dir
    # shellcheck disable=SC2016 # expanded by the inner shell
    setsid -f bash -c 'inside env QT_QPA_PLATFORM=wayland "$0"' "$package/bin/caelestia-shell" > "$dir/shell.log" 2>&1 < /dev/null
    ;;
  key)
    # wtype numbers its keys in order of use, and Hyprland knows Super by its number, 133.
    shift
    lua "hl.config({ input = { resolve_binds_by_sym = true } })"
    filler="$(for i in {1024..1147}; do printf '%b' "\\u$(printf %04x "$i")"; done)"
    inside env LC_ALL=C.UTF-8 wtype "$filler" -s 100 "$@"
    ;;
  run) shift; inside "$@" ;;
  dir) echo "$dir" ;;
  stop)
    kill -9 "$(cat "$dir/pid")" || true
    rm -rf "$dir"
    ;;
  *) sed -n "/^\$D /p" "$(dirname "$0")/SKILL.md"; exit 2 ;;
esac
