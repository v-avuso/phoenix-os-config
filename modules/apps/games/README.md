# Gaming

This module enables Steam, installs Lutris, and packages game-specific compatibility support.
It also installs the [Epic Games Launcher](epic-games-launcher/README.md).
It is imported by [`modules/apps`](../README.md).

Lutris uses `pkgs.lutris-free`; its library and runner settings remain user-managed.
Steam already enables 32-bit graphics support through its NixOS module, so this
module does not duplicate that option or add standalone Wine packages.

## Steam UI scaling

The monitors use a scale of `1.6`, set in the
[host's facts](../../../hosts/phoenix/facts.nix). Steam owns its
UI scale in mutable client settings; Phoenix does not write or replace Steam's
configuration. To match the desktop scale, set Steam's native
**Settings → Accessibility → UI Scaling** slider to **160%**. Steam does not
expose a supported declarative setting for this slider. Avoid the obsolete
`STEAM_FORCE_DESKTOPUI_SCALING` override.

## World of Warcraft

- [WoW Retail](wow/README.md): declarative add-ons, CLI, authentication and daily updates.
