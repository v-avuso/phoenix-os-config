{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  desktopPackages = import ../../desktop/hyprland/packages.nix { inherit inputs pkgs; };
in
{
  imports = map (device: ../../hardware + "/${device}") [
    "audio"
    "dji-hibernate-wakeup"
    "fan-control"
    "monitor-resignal"
    "monitor-usb-recovery"
    "mouse-side-button-debounce"
    "wifi"
    "yubikey-resume-probe"
  ];

  # Bare-metal desktop options belong here.

  # Favor desktop connection reliability while investigating recurring WCN7850
  # stalls. Power saving is a candidate trigger, not a confirmed root cause.
  networking.networkmanager.wifi.powersave = false;

  services.xserver.videoDrivers = [ "nvidia" ];
  boot.kernelPackages = lib.mkForce desktopPackages.kernel.linuxPackages_latest;

  # AusweisApp discovers a paired smartphone card reader through UDP broadcast
  # on port 24727. Its eID activation endpoint is localhost-only.
  networking.firewall.allowedUDPPorts = [ 24727 ];

  hardware.bluetooth.enable = true;
  hardware.graphics.enable = true;

  hardware.nvidia = {
    # Preserve the known-good NVIDIA 595.99.02 driver and firmware for this boot trial.
    # Build its kernel module against the trial kernel.
    package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "595.99.02";
      sha256_64bit = "sha256-6HR3lYv3YwcFSTJL1a1slI66btIQ5EAFs+/4SUD24ew=";
      sha256_aarch64 = "sha256-CCqHZTN2KNOZ4yZp2rDcuRJp9pHfRw47k4m4dWnS/2w=";
      openSha256 = "sha256-T36x/jx8yQ8l3LFp1rZIrTfcSwbGy8YSAvXOUSptpb4=";
      settingsSha256 = "sha256-GYCcnxfKPrTCrsmd25sMyzfC5cqJQJx0c31haooyTYM=";
      persistencedSha256 = "sha256-VyKtF/HdHPQrHHK6opSO69M72LmnGZtauuchj9uuje8=";
    };
    open = true;
    modesetting.enable = true;
    powerManagement = {
      enable = true;
      kernelSuspendNotifier = true;
    };
  };

  nixpkgs.config.allowUnfreePackages = [
    "nvidia-x11"
    "nvidia-settings"
  ];

  # Preserve existing Home Manager backup files, choosing a numbered suffix
  # when the configured backup name is already occupied.
  home-manager.backupFileExtension = lib.mkForce "backup-20260930";
  home-manager.backupCommand = pkgs.writeShellScript "phoenix-home-manager-backup" ''
    target="$1"
    extension="''${HOME_MANAGER_BACKUP_EXT:-backup}"
    backup="$target.$extension"
    suffix=1
    while [ -e "$backup" ] || [ -L "$backup" ]; do
      backup="$target.$extension.$suffix"
      suffix=$((suffix + 1))
    done
    exec ${pkgs.coreutils}/bin/mv -- "$target" "$backup"
  '';
}
