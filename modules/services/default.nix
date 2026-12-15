{
  imports = [
    ./backup
    ./dji-hibernate-wakeup.nix
    ./yubikey-resume-probe.nix
    ./music.nix
    ./nix-gc.nix
    ./syncthing.nix
    ./updates/module.nix
  ];
  # The integrated updater stages reviewed generations; it never reboots.
  services.phoenixUpdates.enable = true;
}
