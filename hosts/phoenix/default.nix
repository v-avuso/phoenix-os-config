# The Phoenix PC: which hardware it has and which features it uses.
{ lib, ... }:
{
  imports = [
    ../../desktop
    ../../modules
    ./backup.nix
    ./facts.nix
    ./graphics.nix
    ./hardware-configuration.nix
    ./secure-boot.nix
    ./sync.nix
  ]
  ++ map (device: ../../hardware + "/${device}") [
    "audio"
    "dji-hibernate-wakeup"
    "fan-control"
    "monitor-resignal"
    "monitor-usb-recovery"
    "mouse-side-button-debounce"
    "wifi"
    "yubikey-resume-probe"
  ];

  # Name of this machine in the installed deployment policy.
  phoenix.target = "metal-4tb";
  # The firmware entry already exists; do not change the boot order.
  boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
  phoenix.agent.wakeupDevices = [ "0000:10:00.4" ];
  hardware.bluetooth.enable = true;
  # Stages reviewed generations and never reboots. The deployment policy knows only this computer.
  services.phoenixUpdates = {
    enable = true;
    addons = true;
  };

  phoenix.wow = {
    enable = true;
    updates = {
      forever.enable = false;
      warnOnlyAddons = [ "github:mantaskazlauskas/chattylittlenpc-vanilla-voiceovers" ];
    };
  };
}
