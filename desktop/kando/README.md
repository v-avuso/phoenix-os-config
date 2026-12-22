# Kando radial menus

Hold a side button and move 100 px to run an entry; release in the center to cancel. The
back button (F24) opens a menu for the current application, the forward button (F23) the
global one: Overview, Terminal, next and previous workspace, Blank screen, Focus blank (side
monitors only, click to wake), Close window and Files. Firefox and ChatGPT can toggle their
sidebar; menus are chosen by application and title, not by web address.

- `home.nix`: package, settings, menus and the user service.
- [`patches/`](patches/README.md): holding a button through the desktop portal.
- [`hyprland/`](hyprland/README.md): bindings, commands and the behaviour in games.

`config.json` and `menus.json` are [mutable settings](../../modules/mutable-settings/README.md)
and also reset when Kando starts: copy what you changed in its editor before a restart. The
menu entry **Kando** opens the editor. It is installed as `menu.kando.Kando.desktop`, because the
portal only accepts shortcuts of an application whose desktop file has its window ID.

A lost shortcut registration sends no event, so `kando-shortcut-recovery.service` looks every
three seconds and restarts Kando when one stays missing.

`tests/run desktop/kando` checks settings, menus, patches and package without a compositor.
