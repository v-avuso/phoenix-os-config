{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.phoenix.refreshGuard;
  guard = pkgs.writeShellApplication {
    name = "phoenix-refresh-guard";
    runtimeInputs = [
      pkgs.gawk
      pkgs.glib # gdbus
      pkgs.jq
      pkgs.socat
    ];
    text = builtins.readFile ./refresh-guard.sh;
  };
in
{
  options.phoenix.refreshGuard = {
    output = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "HDMI-A-2";
      description = "Output whose configured refresh rate is restored after resume or hotplug.";
    };
    mode = lib.mkOption {
      type = lib.types.str;
      example = "3840x2160@240";
      description = "The output's configured Hyprland mode (WIDTHxHEIGHT@HZ).";
    };
  };

  config = lib.mkIf (cfg.output != null) {
    systemd.user.services.phoenix-refresh-guard = {
      Unit = {
        Description = "Restore ${cfg.output} refresh rate after resume or hotplug";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
        ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
      };
      Service = {
        ExecStart = "${lib.getExe guard} ${
          lib.escapeShellArgs [
            cfg.output
            cfg.mode
          ]
        }";
        Environment = [ "PATH=/run/current-system/sw/bin" ];
        Restart = "on-failure";
        RestartSec = 30;
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
