set -uo pipefail

# Reset the xHCI controller behind the LG ULTRAGEAR+ monitor hub when the hub
# is missing. Usage: recover.sh auto|force
#   auto  - do nothing while the hub is enumerated (udev removal, resume)
#   force - reset even when the hub is present (manual test)
export PATH=@RECOVER_PATH@

controller=@CONTROLLER@
hub_id=@HUB_ID@
mode=${1:-auto}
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

if [[ $mode != auto && $mode != force ]]; then
  echo "unknown mode '$mode' (expected auto or force)" >&2
  exit 2
fi
if [[ ! -e $dev ]]; then
  echo "controller $controller not found; nothing to do" >&2
  exit 1
fi
if [[ "$(basename "$(readlink -f "$dev/driver" 2>/dev/null)")" != xhci_hcd && -e $dev/driver ]]; then
  echo "controller $controller is not bound to xhci_hcd; refusing" >&2
  exit 1
fi

if [[ $mode == auto ]] && hub_present; then
  echo "hub $hub_id present on $controller; no reset needed"
  exit 0
fi

echo "mode=$mode: resetting $controller (hub $hub_id $(hub_present && echo present || echo absent))"
if [[ -e $dev/driver ]]; then
  echo "$controller" >"$driver/unbind" || { echo "unbind failed" >&2; exit 1; }
  sleep 2
fi
echo "$controller" >"$driver/bind" || { echo "bind failed; controller left unbound" >&2; exit 1; }

for _ in $(seq 15); do
  if hub_present; then
    echo "hub $hub_id back on $controller after reset"
    exit 0
  fi
  sleep 1
done
# Not a unit failure: an absent hub is also what a powered-off monitor looks like.
echo "hub $hub_id still absent 15 s after reset (monitor off, or the hub needs a power cycle)"
exit 0
