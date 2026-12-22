# Game windows

Keeps games tiled underneath fullscreen instead of floating, on their monitor and
workspace, and tells [Kando](../kando/hyprland/README.md) which windows are games.

- `classification.lua`: decides from window metadata and the class lists. It is shared, so
  it stays available when the rules here are off.
- `game-windows.lua`: static rules, plus events for windows that are recognized late.
- `game-overrides.lua`: workarounds for single games.

## What counts as a game

Caelestia's `game` tag (Steam, Gamescope; `game*` when set dynamically) or the native
`content_type = "game"`. Fullscreen, XWayland or an `.exe` name do not prove it. Name other
windows by the class that `hyprctl clients` shows:

```nix
phoenix.gameWindows.extraClasses = [ "observed-game-class" ];
phoenix.gameWindows.excludedClasses = [ "observed-dialog-class" ];   # wins over everything
phoenix.gameWindows.enable = false;                                  # rules off
```

Dialogs with the same class as their game cannot be told apart. A game window made floating
by hand is tiled again at its next change; exclude its class if you want it floating.

## World of Warcraft

Its main window stays fullscreen on `phoenix.gameWindows.wowMonitor`, which the WoW module
sets. When the game [loses the graphics device](../../modules/apps/games/wow/README.md#known-problems),
its window can shrink or reopen on the monitor under the mouse; the rules put it back without
taking the focus. The price: `Super + F` cannot leave fullscreen. Exclude the class to opt out.

## Open

- **Releasing the mouse** from a game until the next click: Hyprland 0.56.2 offers no way
  for ordinary games; `release_input_capture()` is only for portals. It would need a plugin
  or a patch, off by default.
- **A closed hand as cursor** that stays was seen in the desktop and in games; the cause is
  unknown. An unfinished window move and the game itself are candidates. When it happens,
  release all buttons and keys, note the last action and save `hyprctl rollinglog`.

`tests/run desktop/game-windows` checks classification and rules, not real windows. When a
rule changes, look at fullscreen, overlays, monitor and dialogs of a running game.
