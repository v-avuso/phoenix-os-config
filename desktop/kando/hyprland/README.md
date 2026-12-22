# Kando on Hyprland

`default.nix` connects Kando to Hyprland: commands, window rule, session target and the
recovery of lost shortcuts. `shortcuts.lua` owns the only bindings of F23 and F24, which the
[side button filter](../../../hardware/mouse-side-button-debounce/README.md) sends for the
two side buttons.

- **On the desktop** they open the menus, also with modifiers held.
- **In a [game](../../game-windows/README.md)** they become mouse buttons again: F23 is button
  276, F24 is 275. Games do not reliably recognize F-keys above F15.
- **The press decides.** A hold that began on the desktop ends there, even when the focus
  moves to a game, and the other way round. Otherwise menus or buttons would hang.
- The button goes to the window under the pointer, never to a game in the background.

| Setting | Effect |
| --- | --- |
| `phoenix.kando.gameButtons = "keys"` | Games receive F23 and F24 |
| `phoenix.kando.gameBypass = false` | The menus also open in games |

It relies on Hyprland 0.56.2 asking for the release of a
[shortcut](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/managers/KeybindManager.cpp)
it [dispatched](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/config/lua/bindings/LuaBindingsDispatchers.cpp);
recheck this when Hyprland is updated. The tests use a model of it. In a real game, try both
buttons, holding both, holding while switching windows with Alt-Tab, and Ctrl or Shift.
