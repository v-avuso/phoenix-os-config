{
  imports = [
    ./backup
    ./dji-hibernate-wakeup
    ./monitor-resignal
    ./monitor-usb-recovery
    ./yubikey-resume-probe
    ./music
    ./nix-gc
    ./syncthing
    ./updates
  ];
  # The integrated updater stages reviewed generations; it never reboots.
  services.phoenixUpdates.enable = true;
}
