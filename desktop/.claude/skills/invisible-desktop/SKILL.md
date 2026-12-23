---
name: invisible-desktop
description: Try Hyprland changes (shortcuts, window rules, workspaces, layers, session restore) in an isolated compositor that nobody sees, with this computer's monitors, before deploying. Use for any change to the desktop's Lua configuration.
---

# Invisible desktop

`desktop.sh` runs the worktree's own Hyprland configuration in a sandbox without a screen,
network, D-Bus or access to the live session. Apps are stand-ins: terminals with the right
window class.

```sh
D=desktop/.claude/skills/invisible-desktop/desktop.sh
$D start                                  # build the configuration, start, add the monitors
$D window 6 com.anthropic.Claude Title    # stand-in window on a workspace
$D at 1                                   # pointer and focus to a workspace
$D press "SUPER + C"                      # run what the shortcut is bound to
$D shell                                  # add the Caelestia shell with the declared settings
$D key -P Super_L -M logo -s 900 -p Super_L -m logo   # hold Super for 0.9 s, as wtype arguments
$D state                                  # windows, workspaces, overlays, focus
$D run grim -o DP-1 /box/shot.png         # any command inside; /box is $D dir
$D stop
```

- `start` leaves out the autostart, Caelestia and Kando. Most shortcuts are easiest through
  `press`. Only `key` tests press and release; it types filler into the focused window first.
- **Session restore:** run `hypr-persist` inside with a copy of its configuration whose
  `session_dir` is below `/box` and whose `overrides` start stand-ins, such as
  `foot -a discord`. Its own rules do not work with a Lua configuration.
- **Mouse:** `wlrctl pointer` removes its pointer when it exits, and clicks get lost. Keep
  one alive (panels that open on hover need it too, then move it with `hl.dsp.cursor.move`): `strace -e trace=exit_group -e inject=exit_group:delay_enter=9000000 wlrctl …`.
- Hyprland needs a parent with `xdg_wm_base` 6 (labwc, not sway) and a Mesa GPU; the script
  uses the AMD one.
- **Errors in Lua callbacks** appear only as a message on screen for five seconds, not in
  `configerrors` or the log. Open and close windows, then look at a `grim` screenshot.
