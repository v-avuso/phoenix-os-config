# Local patches

[The Kando package override](../home.nix) applies both patches
to the pinned 2.3.0 source. The [packaging fixture](../tests/packaging.nix)
checks the exact source and wrapper.

- [shortcut-hold.patch](shortcut-hold.patch) forwards portal shortcut
  lifetime into the pointer and gesture handling so F23/F24 can drive held
  menus. Provenance is `15e8cda`, `cdb3b64` and `a13ac6c`. Remove when
  supported Kando behavior passes physical checks for first 100-pixel
  threshold crossing, center-release cancellation, and ordinary keyboard and
  pointer input.
- [portal-app-id.patch](portal-app-id.patch) registers the packaged app
  ID per D-Bus connection so Kando can open global shortcuts on newer
  portals. Provenance is `9811e96` and
  [upstream PR #1416](https://github.com/kando-menu/kando/pull/1416).
  [Kando 3.0](https://github.com/kando-menu/kando/blob/main/docs/changelog.md#kando-300)
  includes an app-ID fix and changes the config schema. Retire when a selected,
  compatible package with its matching desktop entry starts successfully
  and both shortcuts work through the actual Hyprland portal.
