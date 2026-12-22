# Refresh guard

Restores one monitor's configured refresh rate when Hyprland settles on a
lower one after resume or hotplug.

## Intentions

- Problem: after hibernation resume with the HDMI monitor (Dell AW2725Q) in
  standby, Hyprland ran it at 60 Hz instead of 240 Hz until the monitor was
  power-cycled. Hyprland tests the rule's mode, then the next two closest
  modes, then falls back to the EDID-preferred mode (here 4K 60 Hz). It keeps
  the requested rule as active, so `hyprctl reload` sees no change and never
  retries.
- Outcome: the configured rate returns without touching the monitor, and each
  resume leaves a one-line journal record for diagnosis.
- Constraints: no polling, no log noise between events, a bounded number of
  modesets, and no change to the other outputs.

## Behavior

`phoenix-refresh-guard OUTPUT WIDTHxHEIGHT@HZ` runs as a user service bound to
`hyprland-session.target`. It checks the output at startup, 10 s after each
logind resume (`PrepareForSleep false`), and 3 s after each Hyprland
`monitoradded` event for that output. When the output runs more than 1 Hz
below target, it restates the rule through `hyprctl eval 'hl.monitor(...)'`
with the refresh alternating between the target and target − 0.01 Hz. Both
pick the same DRM mode, but the difference forces Hyprland's full mode test.
Attempts back off over 3–192 s (7 attempts, about 6 minutes) and stop on
success or disconnect.

After a correction, the live rule may hold the −0.01 Hz variant; the next
config reload restores the configured value with one extra modeset.

Logs: `journalctl --user -u phoenix-refresh-guard`. Each line reports the
current rate and whether the target mode is in the output's mode list, which
separates a rejected mode (listed) from incomplete EDID (not listed).

The [desktop](../default.nix) passes the main monitor of the host's facts, the same
entry that the Hyprland monitor rule uses.
