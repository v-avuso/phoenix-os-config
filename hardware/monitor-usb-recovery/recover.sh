set -uo pipefail

# Reset the xHCI controller behind the LG ULTRAGEAR+ monitor hub when the hub
# is missing. Usage: recover.sh check GRACE_SECONDS | force
#   check - wait up to GRACE for the hub, reset the controller if still absent
#   force - reset even when the hub is present (manual test)
export PATH=@RECOVER_PATH@

controller=@CONTROLLER@
hub_id=@HUB_ID@
mode=${1:-check}
grace=${2:-0}
dev=/sys/bus/pci/devices/$controller
driver=/sys/bus/pci/drivers/xhci_hcd

hub_present() {
  local f
  for f in "$dev"/usb*/*/idVendor; do
    [[ -r $f ]] || continue
    [[ "$(<"$f"):$(<"${f%/idVendor}/idProduct")" == "$hub_id" ]] && return 0
  done
  return 1
}

# Poll sysfs every 0.2 s for up to $1 seconds; succeed as soon as the hub shows.
wait_for_hub() {
  local steps=$(($1 * 5))
  while ! hub_present; do
    ((steps-- > 0)) || return 1
    sleep 0.2
  done
}

case $mode in
  check) [[ $grace =~ ^[0-9]+$ ]] || { echo "invalid grace '$grace'" >&2; exit 2; } ;;
  force) ;;
  *) echo "unknown mode '$mode' (expected check or force)" >&2; exit 2 ;;
esac
if [[ ! -e $dev ]]; then
  echo "controller $controller not found; nothing to do" >&2
  exit 1
fi
if [[ -e $dev/driver && "$(basename "$(readlink -f "$dev/driver")")" != xhci_hcd ]]; then
  echo "controller $controller is not bound to xhci_hcd; refusing" >&2
  exit 1
fi

# Serialize runs: our own unbind emits the hub removal that triggers a check.
exec 9>/run/phoenix-monitor-usb-recover.lock
flock 9

if [[ $mode == check ]] && wait_for_hub "$grace"; then
  echo "hub $hub_id present on $controller; no reset needed"
  exit 0
fi

echo "mode=$mode: resetting $controller (hub $hub_id $(hub_present && echo present || echo absent))"
if [[ -e $dev/driver ]]; then
  echo "$controller" >"$driver/unbind" || { echo "unbind failed" >&2; exit 1; }
  sleep 1
fi
echo "$controller" >"$driver/bind" || { echo "bind failed; controller left unbound" >&2; exit 1; }

start=$SECONDS
if wait_for_hub 15; then
  echo "hub $hub_id back on $controller $((SECONDS - start)) s after reset"
else
  # Not a unit failure: an absent hub is also what a powered-off monitor looks like.
  echo "hub $hub_id still absent 15 s after reset (monitor off, or the hub needs a power cycle)"
fi
exit 0
