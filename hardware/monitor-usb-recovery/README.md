# Monitor USB hub recovery

Recovers the YubiKey Bio's USB path when the LG ULTRAGEAR+ (DP-2) monitor hub
drops off the bus, so no one has to replug cables behind the PC.

## Intentions

- Keep the YubiKey Bio, which sits on the monitor hub, usable without
  physically replugging cables.
- Touch only the controller that serves that hub; never reset other USB devices.
- Stay harmless when the hub is legitimately absent (monitor off).

## Path and failure

YubiKey → desk extension → LG ULTRAGEAR+ hub (`0bda:5411` USB 2,
`0bda:0411` USB 3) → upstream cable → AMD xHCI `0000:10:00.3` (buses 1/2).
That controller serves nothing else.

On 2026-12-19 at 14:07 the hub disconnected cleanly on both buses: no xHCI
errors, the display stayed on. It stayed absent through two S3 resumes, which
logged no controller or root-hub reset. Replugging the upstream cable on 2026-12-20
brought it back. The trigger is unknown (journal retention starts 2026-12-17);
the controller itself was healthy.

## Behaviour

Checks react to events and poll sysfs every 0.2 s; a run resets the
controller as soon as its grace window passes without the hub.

- **udev:** both hub IDs get `power/control=on` (no runtime autosuspend).
  Removal of `0bda:5411` under the controller starts
  `phoenix-monitor-usb-recover-removed` (reset unless the hub returns within
  3 s) and `phoenix-monitor-usb-recover-fallback` (one retry 30 s later, only
  if still absent).
- **Resume:** `phoenix-monitor-usb-recover-resume` resets if the hub is not
  there 3 s after wake. **Boot:** `phoenix-monitor-usb-recover-boot` allows
  10 s for first enumeration.
- **Manual:** `systemctl start phoenix-monitor-usb-recover@force` resets even
  while the hub is present (asks Polkit).
- Runs are serialized by a lock, so the removal caused by a reset only
  rechecks. The reset is an `xhci_hcd` unbind/bind of `0000:10:00.3`; each run
  logs whether and how fast the hub returned:
  `journalctl -u 'phoenix-monitor-usb-recover*'`.

The lock screen's slow key after resume is a separate cause, handled in the
[Caelestia U2F patch](../../desktop/caelestia/patches/README.md).

## Limits

A controller reset re-drives the bus; it cannot re-power a self-powered hub.
If the hub stays absent after a reset with the monitor on, the hub itself is
stuck and needs a monitor power cycle. Set `controller` in the host's `facts.nix` if
the cable moves to another PC port.
