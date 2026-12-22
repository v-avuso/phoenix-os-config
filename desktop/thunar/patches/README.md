# Local patches

- [thunar-live-user-css.patch](thunar-live-user-css.patch) refreshes an
  app-scoped provider when Caelestia writes valid GTK3 CSS and retains the
  last good rules on errors. [The Thunar system module](../default.nix)
  applies it. Provenance is `eb5f275`. Remove when native behavior can switch
  the palette in a running Thunar instance and retain the prior valid rules
  after a bad update. The [Thunar fixture](../tests/thunar.nix)
  exercises both patches.
