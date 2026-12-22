# Monitor resignal

Brings the left monitor (LG 27GN950, DP-1) back after it is switched off and on.

## Intentions

- Problem: after a power cycle the monitor stayed on "no signal" until the PC
  was restarted, even after 30 s without mains power.
- Outcome: the picture returns by itself about 15 s after power-on.
- Constraints: no polling, no idle process, no patched driver or compositor,
  and no change to the other outputs.

## Cause

The kernel never reports that DP-1 was disconnected. During a recorded power
cycle (2026-12-22, driver 595.99.02) there was no DRM hotplug event and the
connector stayed `connected`, so Hyprland kept sending to a link the monitor had
dropped. Changing the refresh rate brought the picture back. The right monitor's power cycle does reach the desktop. Whether the
monitor, its cable or the NVIDIA driver hides the disconnect is unknown;
swapping the two DisplayPort cables would separate the cable from the rest.

## Behaviour

The monitor's USB control port does disappear and return. Its return makes udev
start the user service `phoenix-monitor-resignal`, which waits 12 s, switches
the output to its lowest other refresh rate for 2 s, then restores the rate it
had. The mode change restarts the link. DPMS off/on is unsuitable: any mouse
movement cancels it.

The port also returns on resume from sleep, so the left screen blinks once
then. At login the service is skipped because Hyprland is not up yet.

Logs: `journalctl --user -u phoenix-monitor-resignal`.

## Limits

Needs the monitor's USB cable. Set `usbSerial` and `output` in the host's `facts.nix`
if the monitor is replaced or moved to another port, or remove the module once
DP-1 reports its own hotplug.
