# Local patches

- [portal-app-id.patch](portal-app-id.patch)
  forwards the request's app ID to the picker so Hue alone can auto-pick its
  screen by layout and default the restore-token checkbox. [The portal override](../portal.nix)
  applies it to inspected versions 1.4.1 and 1.5.0. Provenance is `1f9f810`
  and `762bd12`. Retire when a supported picker interface provides equivalent
  app identity and the [isolated consent check](../README.md#checks)
  confirms the checkbox defaults only for Hue and unrelated apps still need
  explicit source approval.
