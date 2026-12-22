set -uo pipefail

# Diagnostic only: record whether the YubiKey Bio is enumerated and answers
# CTAPHID after resume. It never resets, rebinds or reauthorizes the device.
export PATH=@PROBE_PATH@

found=0
for dev in /sys/bus/usb/devices/*; do
  [[ -r "$dev/idVendor" && "$(<"$dev/idVendor")" == 1050 ]] || continue
  found=1
  name=${dev##*/}
  echo "device $name $(<"$dev/idVendor"):$(<"$dev/idProduct") product='$(cat "$dev/product" 2>/dev/null)'" \
    "devnum=$(<"$dev/devnum") control=$(<"$dev/power/control")" \
    "runtime=$(cat "$dev/power/runtime_status" 2>/dev/null) persist=$(cat "$dev/power/persist" 2>/dev/null)"

  shopt -s nullglob
  nodes=("$dev"/*/*/hidraw/hidraw* "$dev"/*/hidraw/hidraw*)
  shopt -u nullglob
  if ((${#nodes[@]} == 0)); then
    echo "device $name: no hidraw node"
    continue
  fi
  for node in "${nodes[@]}"; do
    hidraw=/dev/${node##*/}
    # INIT + GetInfo needs no touch or PIN; stderr distinguishes busy from dead.
    if out=$(timeout 5 fido2-token -I "$hidraw" 2>&1); then
      echo "device $name $hidraw: CTAP probe ok: $(grep -m1 '^version' <<<"$out")"
    else
      echo "device $name $hidraw: CTAP probe FAILED (exit $?): $(tr '\n' ' ' <<<"$out" | cut -c1-300)"
    fi
  done
done

if ((found == 0)); then
  echo "no Yubico USB device enumerated; present: $(
    for d in /sys/bus/usb/devices/*; do
      [[ -r "$d/idVendor" ]] && printf '%s=%s:%s ' "${d##*/}" "$(<"$d/idVendor")" "$(<"$d/idProduct")"
    done
  )"
fi
exit 0
