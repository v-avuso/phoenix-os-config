# Quick view

A shortcut shows an app over the current workspace, on the screen in use, and the next press
sends it back. The [desktop](../default.nix) sets the apps: Claude on Super+C, Obsidian on
Super+O.

Hyprland keeps a window on exactly one workspace, so the app is not mirrored. The view
borrows the real window: it moves to a special workspace, which Caelestia shows with an icon
in the bar, and returns when the view closes in any way.

- **Fills the screen:** a view shows one window, also when the app was tiled beside another
  one. Several windows lie behind each other.
- **Home:** stored as a tag on the window, so it survives a configuration reload. A window
  that a login restored into the view has none and stays on the workspace where it is closed.
- **Not running:** the shortcut starts the app in the view.
- **Several windows:** `instance` is a Lua pattern that finds, for example, the vault in an
  Obsidian title. With more than one, a menu asks; click one or press Enter. Several windows
  of one vault count as one, the last used.
- **Shared workspace:** a returning window is tiled again and can change sides with its
  neighbour.

## Apps that live in the view

An app with a `desktopEntry`, here Obsidian, stays in the view when its shortcut started it.
A window moves to the current workspace, and lives there until it closes, when

- the app is opened from the launcher, whose desktop entry this module replaces, or
- the app itself opens or activates it, such as a second vault chosen inside Obsidian.
  "Itself" means that one of its windows was in use just before, so links from other apps
  and a login restore leave the view alone.

An app that starts in the view may reopen several windows: those of the first 20 seconds
stay there. The launcher entry hides the start command from
[hypr-persist](../hypr-persist/README.md), so the desktop sets it in `launchCommands`.

`tests/run desktop/quick-view` checks the logic with a simulated compositor. Moving windows,
the menu and restoring a session need a real one.
