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

- **udev:** both hub IDs get `power/control=on` (no runtime autosuspend).
  Removal of `0bda:5411` under the controller starts
  `phoenix-monitor-usb-recover-removed`, which waits 20 s and then resets the
  controller if the hub is still missing.
- **Resume:** `phoenix-monitor-usb-recover-resume` does the same 10 s after
  each sleep transition.
- **Manual:** `systemctl start phoenix-monitor-usb-recover@auto` (or `@force`
  to reset while the hub is present; asks Polkit).
- The reset is an `xhci_hcd` unbind/bind of `0000:10:00.3`. Each run logs
  whether the hub returned: `journalctl -u 'phoenix-monitor-usb-recover*'`.

## Limits

A controller reset re-drives the bus; it cannot re-power a self-powered hub.
If the hub stays absent after a reset with the monitor on, the hub itself is
stuck and needs a monitor power cycle. Update `controller` in `default.nix` if
the cable moves to another PC port.
