{ pkgs, lib, ... }:

let
  # Metal-specific identity of the left LG 27GN950 (DP-1); see README.
  output = "DP-1";
  usbSerial = "010NTEPE3236";

  resignal = pkgs.writeShellApplication {
    name = "phoenix-monitor-resignal";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ./resignal.sh;
  };
in
{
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
}
