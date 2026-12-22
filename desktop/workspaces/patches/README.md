# Local patches

[The plugin package](../overview.nix) selects each patch with
its matching Hyprland ABI. The [workspace guide](../README.md)
describes the five-preview grid and window drag-and-drop.

- [persistent-previews.patch](persistent-previews.patch)
  includes persistent empty workspaces in the Hyprland 0.56.2 build.
  Provenance is `52d6c22`. Retire with that ABI or when native previews
  include those workspaces and window dragging still works.
- [persistent-previews-057.patch](persistent-previews-057.patch)
  includes persistent empty workspaces using the regular-workspace type for
  Hyprland 0.57.0. Provenance is `0223c80`. Retire with that ABI or after the
  same preview and drag-and-drop checks pass on a compatible native build.
