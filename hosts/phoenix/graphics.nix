# NVIDIA driver and the kernel it is built for.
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
  services.xserver.videoDrivers = [ "nvidia" ];
  boot.kernelPackages = lib.mkForce desktopPackages.kernel.linuxPackages_latest;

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
}
