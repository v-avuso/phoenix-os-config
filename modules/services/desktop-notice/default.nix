# Desktop notices from system services, above all: a background job failed.
{ config, lib, pkgs, user, ... }:
let
  cfg = config.phoenix.desktopNotice;
  bus = "/run/user/${toString config.users.users.${user.name}.uid}/bus";
  script = pkgs.writeShellScript "phoenix-failed" ''
    case "$1" in
      ${lib.concatStrings (
        lib.mapAttrsToList (unit: title: ''
          ${unit}) title=${lib.escapeShellArg title} ;;
        '') cfg.failures
      )}
      *) exit 2 ;;
    esac
    exec ${pkgs.libnotify}/bin/notify-send --app-name=Phoenix --urgency=normal \
      "$title" "See journalctl -u $1"
  '';
in
{
  options.phoenix.desktopNotice = {
    failures = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example.nix-gc = "The weekly cleanup failed";
      description = "System services whose failure is shown on the desktop, with the title of the notice.";
    };
    serviceConfig = lib.mkOption {
      type = lib.types.attrs;
      readOnly = true;
      description = "Sandbox for a service that only sends a desktop notice.";
      default = {
        Type = "oneshot";
        User = user.name;
        Group = "users";
        Environment = "DBUS_SESSION_BUS_ADDRESS=unix:path=${bus}";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        # ProtectHome=true also hides /run/user, including the session bus.
        # Expose only its socket through the otherwise empty home namespace.
        ProtectHome = "tmpfs";
        BindReadOnlyPaths = [ "-${bus}" ];
      };
    };
  };

  config.systemd.services = lib.mkIf (cfg.failures != { }) (
    lib.mapAttrs (unit: _: { unitConfig.OnFailure = [ "phoenix-failed@${unit}.service" ]; }) cfg.failures
    // {
      "phoenix-failed@" = {
        description = "Tell the desktop user that %i failed";
        serviceConfig = cfg.serviceConfig // { ExecStart = "${script} %i"; };
      };
    }
  );
}
