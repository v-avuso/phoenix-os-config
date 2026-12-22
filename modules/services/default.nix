{
  imports = import ../discover.nix "default.nix" ./.;
  # The integrated updater stages reviewed generations; it never reboots.
  services.phoenixUpdates.enable = true;
}
