# Quick view

A shortcut shows an app over the current workspace, on the screen in use, and the next press
sends it back. The [desktop](../default.nix) sets the apps: Claude on Super+C, Obsidian on
Super+O.

Hyprland keeps a window on exactly one workspace, so the app is not mirrored. The view
borrows the real window: it moves to a special workspace, which Caelestia shows with an icon
in the bar, and returns when the view closes in any way.

- **Home:** stored as a tag on the window, so it survives a configuration reload. A window
  that a login restored into the view has none and stays on the workspace where it is closed.
- **Already in front:** the shortcut only focuses an app on the current workspace.
- **Not running:** the shortcut starts the app, which then opens like any other.
- **Several windows:** `instance` is a Lua pattern that finds, for example, the vault in an
  Obsidian title. With more than one, a menu asks; click one or press Enter. Several windows
  of one vault count as one, the last used.
- **Shared workspace:** a returning window is tiled again and can change sides with its
  neighbour.

`tests/run desktop/quick-view` checks the logic with a simulated compositor. Moving windows,
the menu and restoring a session need a real one.
