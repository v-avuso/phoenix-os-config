{
  imports = [
    ./backup
    ./dji-hibernate-wakeup.nix
    ./monitor-resignal
    ./monitor-usb-recovery
    ./yubikey-resume-probe.nix
    ./music.nix
    ./nix-gc
    ./syncthing.nix
    ./updates/module.nix
  ];
  # The integrated updater stages reviewed generations; it never reboots.
  services.phoenixUpdates.enable = true;
}
