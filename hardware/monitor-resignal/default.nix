{ config, pkgs, lib, ... }:

let
  inherit (config.phoenix.hardware.monitorResignal) output usbSerial;

  resignal = pkgs.writeShellApplication {
    name = "phoenix-monitor-resignal";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ./resignal.sh;
  };
in
{
  options.phoenix.hardware.monitorResignal = {
    output = lib.mkOption {
      type = lib.types.str;
      example = "DP-1";
      description = "Connector of the monitor that loses its picture.";
    };
    usbSerial = lib.mkOption {
      type = lib.types.str;
      example = "010NTEPE3236";
      description = "Serial number of the monitor's USB control port; see README.";
    };
  };

  config = {
    # Started by the udev rule below; nothing runs between power cycles.
    systemd.user.services.phoenix-monitor-resignal = {
      description = "Restart the ${output} signal after the monitor powers on";
      unitConfig.ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
      # hyprctl comes from the running system, matching the compositor.
      environment.PATH = lib.mkForce "/run/current-system/sw/bin";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe resignal} ${output}";
      };
    };

    services.udev.extraRules = ''
      # The left monitor's USB control port returning means it was powered on.
      ACTION=="add|change", SUBSYSTEM=="tty", ENV{ID_VENDOR_ID}=="043e", ENV{ID_SERIAL_SHORT}=="${usbSerial}", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="phoenix-monitor-resignal.service"
    '';
  };
}
