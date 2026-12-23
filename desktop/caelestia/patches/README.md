# Local patches

- [caelestia-gtk-thunar.patch](caelestia-gtk-thunar.patch)
  makes the CLI generate matching light and dark GTK3 theme names and legible
  Thunar selection colors. [Caelestia's CLI override](../home.nix)
  appends it to the upstream custom patch phase. Provenance is `eb5f275`.
  Remove once the selected generator sets the correct theme and renders
  focused, unfocused and multiple selections in icon and detailed views.
- [caelestia-idle-command.patch](caelestia-idle-command.patch)
  connects manual IPC blanking and automatic idle actions to the
  [blanking overlay](../idle/README.md).
  [The shell override](../home.nix) applies it and supplies the
  overlay QML. Provenance is `887d097`. Remove when a supported shell interface
  preserves immediate blanking on every output, explicit restore, the one-second
  input grace period and automatic idle, lock and cursor behavior.
- [caelestia-audio-popout.patch](caelestia-audio-popout.patch)
  changes volume when scrolling on the bar's audio icon or anywhere in its
  popout, and makes the popout's "Open settings" start `general.apps.audio`
  (pwvucontrol) instead of Caelestia's audio page; no setting covers either.
  [The shell override](../home.nix) applies it. Provenance is
  this patch's introducing commit. Remove when upstream offers both. Check by
  scrolling on the icon, the popout's empty area and its slider (one step
  each), on workspaces (still switches), and by pressing the button.
- [caelestia-hidden-bar.patch](caelestia-hidden-bar.patch)
  shows the hidden bar while the global shortcut `caelestia:bar` is held, on the focused
  monitor and without reserving space, keeps the launcher closed after holding the key
  for half a second, and widens the hover area from 2 pixels to three
  quarters of the bar. Dragging no longer pins the bar while hover is on: with the wide
  area, selecting text from the edge would. [The shell override](../home.nix) applies it.
  Provenance is this patch's introducing commit. Remove when upstream offers a
  hold shortcut and a hover width. Check with `shell` and `key` of the
  [invisible desktop](../../.claude/skills/invisible-desktop/SKILL.md): hold and release
  Super, also with a shortcut in between, and tap it for the launcher.
- [caelestia-u2f-lock.patch](caelestia-u2f-lock.patch) adds an
  optional user-verified security-key PAM context alongside password unlock.
  [The shell override](../home.nix) binds the PAM module.
  Provenance is `c87e7dd`. Remove when the supported lock setup offers
  equivalent security-key unlock and allows a password after an absent or
  rejected key. It also replaces a security-key request left over from before
  sleep on resume: that request stayed stuck ~17 s after wake (2026-12-18/19
  journals), delaying the key on the lock screen. Exercise key success, retry,
  failure feedback, password recovery and touch right after resume with the
  physical device. See the [PAM guide](../../../modules/security/YUBIKEY_PAM.md).
- [quickshell-hyprland-stale-workspace.patch](quickshell-hyprland-stale-workspace.patch)
  removes a Hyprland toplevel from its previous workspace whenever its
  workspace changes. Upstream only does so for `movewindowv2`; a `j/clients`
  snapshot taken before a move and parsed after it left login windows that
  rules move off workspace 6 listed there for the session. A fullscreen window
  among them hid the Caelestia bar and blocked its drawers on that workspace.
  [Caelestia's shell override](../home.nix) builds the patched
  Quickshell from the source Caelestia pins. Provenance is the commit that adds
  this entry; upstream `master` still lacks the removal (checked 2026-12-18).
  Remove when the selected Quickshell source removes stale members itself and
  the [membership check](../tests/quickshell-workspace-membership/run.sh)
  passes against the unpatched build; it fails on the unpatched 0.3.1.
