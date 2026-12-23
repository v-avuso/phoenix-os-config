# Caelestia

The [Caelestia](https://github.com/caelestia-dots) shell on Hyprland: bar,
launcher, lock screen, notifications, volume and theme.

- **Settings:** `shell.json` is a [mutable setting](../../modules/mutable-settings/README.md).
  Try changes in the shell, then copy the ones worth keeping into `home.nix`.
- **Idle and lock:** the screens go black after 300 seconds without input and keep
  their signal, so windows stay where they are. See [display blanking](idle/README.md).
  Super+Shift+L and the down gesture suspend the computer.
- **Unlock:** YubiKey fingerprint or password.
- **Overlays:** Discord lives on Super+D and Psysonic on Super+M, not on a normal
  workspace. The shortcut starts a missing app and fetches one that was moved away. New
  windows of both stay hidden until then. Their launcher entries open the overlay too; a
  Discord link goes to the app. [Quick view](../quick-view/README.md) shows Claude and
  Obsidian, which may also live on a workspace.
- **Bar:** hidden, and never moves windows. It comes and goes with the launcher, and shows
  while the pointer is at the left edge of a screen. That stripe, three quarters of the bar
  wide, takes the clicks there; turn it off with "Show on hover" in the
  shell's taskbar settings, or `bar.showOnHover` in `home.nix`.
- **Space:** no frame around the screen; dashboard, volume and the other panels still open
  at its edges. One window fills the screen to the last pixel, with square
  corners. Several get small gaps, thin borders and round corners. A thin glow inside its
  edge marks the active window. Size and gaps animate, corners switch at once,
  because Hyprland cannot animate them. An overlay with one window fills the screen too.
- **VSCodium:** Super+Alt+C, because Super+C shows Claude.
- **Service:** Caelestia's own user service owns the shell process. A package
  change restarts it, so commands always reach the running version.
- **Local changes:** [patches](patches/README.md), each with its removal condition.

`home.nix` offers options for monitors, keyboard layout, extra Lua and commands to
run before logout. The [desktop wiring](../default.nix) fills them in.
