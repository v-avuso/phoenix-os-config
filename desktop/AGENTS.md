# Home/session integration

- Packaging fixtures for held desktop apps should obtain the source and version
  from the evaluated host package set. Raw flake inputs omit package holds and
  can select a different source or fail to find the installed wrapper.
- Caelestia volume steps have two owners: shell `services.audioIncrement`
  controls pointer scrolling; Hyprland `volumeStep` controls media keys/knobs.
  Check both paths when changing volume increments.
- For live Hyprland commands, check the installed `hyprctl --help` before choosing
  an interface. Phoenix uses Lua Hyprland: launch a fixed executable with
  `hyprctl eval 'hl.exec_cmd("/absolute/executable")'`; legacy `dispatch exec`
  may be rejected. Match the session startup API without restarting the desktop.
  Check the command's exit status and output: a discarded rejection looks like
  an app failure. For app checks prefer `systemd-run --user --collect -E AI_AGENT` and read
  its journal; the variable sends the window to the [agents' workspace](agent-windows/README.md).
- Before Home Manager takes over a path, check for an existing symlink there and
  move it aside first. The backup command only covers regular files, so a foreign
  link fails activation and rolls the whole deployment back.
- Try shortcuts, window rules, workspaces and session restore in the
  [invisible desktop](.claude/skills/invisible-desktop/SKILL.md) before deploying.
- V uses Super mostly for shortcuts: nothing may appear while it is merely held. Marks such
  as the active window's glow are drawn inside windows and never cost them space.
