{ config, lib, pkgs, ... }:

{
  # Native pre-switch checks cover both human nixos-rebuild and broker activation.
  system.preSwitchChecks.phoenixDesktop = lib.mkIf config.programs.hyprland.enable ''
    case "''${2-}" in
      test|switch|check)
        ${pkgs.python3}/bin/python3 -I ${./desktop-live-check.py} \
          ${config.programs.hyprland.package}/bin/Hyprland
        ;;
    esac
  '';

  services.xserver.enable = true;

  # Plasma hosts keep SDDM; the Hyprland host uses greetd + ReGreet (../login).
  services.displayManager.sddm.enable = config.services.desktopManager.plasma6.enable;

  # Phoenix Secret Service provider; its PAM hook only unlocks with a matching password.
  services.gnome.gnome-keyring.enable = lib.mkIf (config.networking.hostName == "phoenix") true;

  # Caelestia consumes UPower and PowerProfiles directly; these are shared
  # desktop services rather than implicit dependencies of the VM's Plasma.
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;

  services.xserver.xkb = {
    layout = "us";
  };

  services.printing.enable = true;

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
}
