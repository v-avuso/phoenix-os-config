#!/usr/bin/env bash
# Starts an app build on an invisible screen with an empty home, without the desktop,
# its session bus, the GPU or saved sign-ins. Succeeds once a drawn window stays open.
set -euo pipefail

if [ "${1:-}" != --inside ]; then
  exec timeout --kill-after=10 180 bwrap --die-with-parent --unshare-pid --unshare-ipc \
    --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /home --tmpfs /run/user --tmpfs /root \
    --dir /tmp/home --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/home --chdir /tmp/home \
    --unsetenv WAYLAND_DISPLAY --unsetenv NIXOS_OZONE_WL --unsetenv DBUS_SESSION_BUS_ADDRESS \
    --unsetenv XDG_CONFIG_HOME --unsetenv XDG_CACHE_HOME --unsetenv XDG_DATA_HOME --unsetenv XDG_STATE_HOME \
    -- xvfb-run -a -s '-screen 0 1280x800x24 -extension GLX -nolisten local' \
    dbus-run-session --config-file="$DBUS_CONFIG" -- bash "$0" --inside "$1"
fi

"$2/bin/claude-desktop" --ozone-platform=x11 --password-store=basic >/tmp/app.log 2>&1 &
app=$!

# A window of one flat colour is an app that hangs before its first page.
drawn() {
  xwininfo -root -tree | grep -q '"claude-desktop"' &&
    [ "$(xwd -silent -root | magick xwd:- -format %k info:)" -gt 50 ]
}

good=0
for _ in {1..60}; do
  sleep 2
  kill -0 "$app" 2>/dev/null || { echo "The app exited:"; tail -n 20 /tmp/app.log; exit 1; }
  if drawn; then good=$((good + 1)); else good=0; fi
  [ "$good" -lt 5 ] || { echo "The app opened its window and stayed open."; exit 0; }
done
echo "The app drew no window within two minutes:"
tail -n 20 /tmp/app.log
exit 1
