{ config, lib, pkgs, user, utils, ... }:

let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.services.phoenixBackup;
  state = "/var/lib/phoenix-backup";
  notices = "/run/phoenix-backup-notices";
  phoneOutbox = "/var/lib/phoenix-backup-phone";
  phoneRepository = "${phoneOutbox}/repository";
  phoneMount = "${utils.escapeSystemdPath phoneRepository}.mount";
  phoneShare = "${user.homeDirectory}/sync/backup";
  phoneGroup = "users";
  uid = toString config.users.users.${user.name}.uid;
  rustic = "${pkgs.rustic}/bin/rustic";
  settings = with types; {
    compression = mkOption { type = ints.between 1 22; };
    keepDaily = mkOption { type = ints.positive; };
    keepWeekly = mkOption { type = ints.positive; };
    minFreeBytes = mkOption { type = ints.positive; };
    changeCount = mkOption { type = ints.positive; };
    changePercent = mkOption { type = ints.between 1 100; };
    changePercentMinCount = mkOption { type = ints.positive; };
    growthBytes = mkOption { type = ints.positive; };
    growthPercent = mkOption { type = ints.between 1 100; };
    growthPercentMinBytes = mkOption { type = ints.positive; };
    gitIgnore = mkOption { type = bool; };
    excludes = mkOption { type = listOf str; };
    inclusionRules = mkOption { type = listOf str; };
  };
  groups = lib.mapAttrs (_: group:
    let
      effective = cfg.defaults // lib.filterAttrs (_: value: value != null) group.overrides;
      rules = effective.inclusionRules ++ lib.optionals effective.gitIgnore [ "!.git" "!.git/**" ];
    in {
      inherit (group) sources optionalSources verificationDirectory;
      settings = effective;
      ignoreFile = if rules == [ ] then null else
        toString (pkgs.writeText "phoenix-rustic-inclusions" (lib.concatLines rules));
    }
  ) cfg.groups;
  runtime = pkgs.writeText "phoenix-backup.json" (builtins.toJSON {
    inherit state notices rustic groups;
    inherit (cfg) destination;
    inherit (cfg) retryDelays;
    du = "${pkgs.coreutils}/bin/du";
    profile = toString (pkgs.writeText "phoenix-rustic-automation.toml" "[global]\n");
    phone = if cfg.phone.enable then {
      gid = config.users.groups.${phoneGroup}.gid;
      inherit (cfg.phone) warnBytes deleteCount;
    } else null;
  });
  runner = pkgs.writeText "phoenix-backup.py" (builtins.readFile ./runner.py);
  linkPhoneShare = pkgs.writeShellScript "phoenix-backup-phone-share" ''
    share=${lib.escapeShellArg phoneShare}
    outbox=${lib.escapeShellArg phoneOutbox}
    if [[ -L "$share" && "$(${pkgs.coreutils}/bin/readlink -- "$share")" == "$outbox" ]]; then
      exit 0
    fi
    exec ${pkgs.coreutils}/bin/ln -sT -- "$outbox" "$share"
  '';
  run = action: "${pkgs.python3}/bin/python3 -I ${runner} ${runtime} ${action}";
  job = action: {
    description = "Phoenix Rustic backup (${action})";
    unitConfig.OnFailure = "phoenix-backup-failed@${action}.service";
    restartIfChanged = false;
    wants = lib.optional (cfg.phone.enable && action == "initial") phoneMount;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = run action;
      TimeoutStartSec = "12h";
      StateDirectory = "phoenix-backup";
      StateDirectoryMode = "0700";
      WorkingDirectory = state;
      UMask = "0077";
      User = "root";
      Group = "root";
      Nice = 10;
      IOSchedulingClass = "idle";
      NoNewPrivileges = true;
      CapabilityBoundingSet = [ "CAP_DAC_READ_SEARCH" ];
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      PrivateDevices = true;
      PrivateNetwork = true;
      # One explicitly nominated worktree is on the host's /tmp.
      PrivateTmp = false;
      ReadWritePaths = [ notices ];
      SupplementaryGroups = lib.optional cfg.phone.enable phoneGroup;
    };
    environment = { HOME = state; XDG_CONFIG_HOME = state; };
  };
  notifyScript = pkgs.writeShellScript "phoenix-backup-notify" ''
    case "$1" in
      warnings)
        body="$(<${notices}/warnings)"
        if [[ -z "$body" ]]; then exit 0; fi
        ;;
      daily|weekly|full|initial)
        body="The $1 job failed. See journalctl -u phoenix-backup-$1.service."
        ;;
      *) exit 2 ;;
    esac
    exec ${pkgs.libnotify}/bin/notify-send --app-name=Phoenix --urgency=normal \
      "Phoenix backup needs attention" "$body"
  '';
  notifier = mode: {
    description = "Notify the Phoenix desktop of Rustic backup issues";
    serviceConfig = {
      Type = "oneshot";
      User = user.name;
      Environment = "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${uid}/bus";
      ExecStart = "${notifyScript} ${mode}";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = "tmpfs";
      BindReadOnlyPaths = [ "-/run/user/${uid}/bus" ];
    };
  };
  calendar = action: value: {
    description = "Schedule Phoenix Rustic backup (${action})";
    wantedBy = [ "timers.target" ];
    timerConfig = { OnCalendar = value; Persistent = true; };
  };
  absolute = path: lib.hasPrefix "/" path && path != "/" &&
    !lib.hasSuffix "/" path && !(lib.hasInfix "//" path) &&
    builtins.match ".*/\\.\\.?(/.*)?" path == null;
  overlap = left: right:
    left == right || lib.hasPrefix "${left}/" right || lib.hasPrefix "${right}/" left;
in
{
  options.services.phoenixBackup = {
    enable = mkEnableOption "protected, local Rustic backups";
    destination = mkOption {
      type = types.str;
      default = "${state}/repositories";
      description = "Repository parent below Phoenix's protected state directory on the root filesystem.";
    };
    daily = mkOption { type = types.str; default = "*-*-* 05:00:00 Europe/Berlin"; };
    retryDelays = mkOption {
      type = types.listOf types.ints.positive;
      default = [ 60 300 900 ];
      description = "Seconds to wait after each failed attempt before retrying unfinished backup work.";
    };
    weekly = mkOption { type = types.str; default = "Sun *-*-* 03:15:00"; };
    full = mkOption { type = types.str; default = "*-*-01 04:15:00"; };
    phone = {
      enable = mkEnableOption "a read-only Syncthing mirror of the encrypted personal repository";
      warnBytes = mkOption {
        type = types.ints.positive;
        default = 4 * 1024 * 1024 * 1024;
        description = "Warn when the mirrored repository's allocated space reaches this size.";
      };
      deleteCount = mkOption {
        type = types.ints.positive;
        default = 10;
        description = "Number of removals since the comparison snapshot that suspends personal retention.";
      };
      syncPath = mkOption { type = types.str; readOnly = true; default = phoneShare; };
    };
    defaults = mkOption {
      type = types.submodule { options = lib.mapAttrs (name: option: option // {
        default = {
          compression = 3;
          keepDaily = 28;
          keepWeekly = 8;
          minFreeBytes = 20 * 1024 * 1024 * 1024;
          changeCount = 2500;
          changePercent = 20;
          changePercentMinCount = 30;
          growthBytes = 2 * 1024 * 1024 * 1024;
          growthPercent = 25;
          growthPercentMinBytes = 64 * 1024 * 1024;
          gitIgnore = false;
          excludes = [ ".stfolder" ".stversions" ];
          inclusionRules = [ ];
        }.${name};
      }) settings; };
      default = { };
    };
    groups = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          sources = mkOption { type = types.nonEmptyListOf types.str; };
          optionalSources = mkOption { type = types.listOf types.str; default = [ ]; };
          verificationDirectory = mkOption {
            type = types.str;
            description = "Source subtree from which first-run verification restores a regular file.";
          };
          overrides = mkOption {
            type = types.submodule { options = lib.mapAttrs (_: option: mkOption {
              type = types.nullOr option.type;
              default = null;
            }) settings; };
            default = { };
          };
        };
      });
      default = { };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = absolute cfg.destination && lib.hasPrefix "${state}/" cfg.destination
          && !overlap cfg.destination "${state}/keys" && !overlap cfg.destination "${state}/verification"
          && !overlap cfg.destination "${state}/status";
        message = "Phoenix backup destination must be a dedicated path below ${state}.";
      }
      {
        assertion = cfg.groups != { } && lib.all (name: builtins.match "[a-z][a-z0-9-]*" name != null)
          (lib.attrNames cfg.groups);
        message = "Phoenix backup requires named groups with lowercase alphanumeric and hyphen names.";
      }
      {
        assertion = !cfg.phone.enable || cfg.groups ? personal;
        message = "Phone mirroring requires the personal group.";
      }
      {
        assertion = lib.all (group:
          lib.all (path: absolute path && !overlap path state && !overlap path notices
            && !overlap path phoneOutbox && !overlap path phoneShare)
            (group.sources ++ group.optionalSources)
          && absolute group.verificationDirectory
          && lib.any (path: path == group.verificationDirectory || lib.hasPrefix "${path}/" group.verificationDirectory)
            group.sources
        ) (lib.attrValues groups);
        message = "Phoenix backup source paths must be absolute, disjoint from backup state, and cover the verification directory.";
      }
    ];
    environment.systemPackages = [ pkgs.rustic ];
    environment.etc = lib.mapAttrs' (name: _: lib.nameValuePair "rustic/phoenix-backup-${name}.toml" {
      source = (pkgs.formats.toml { }).generate "phoenix-backup-${name}.toml" {
        repository = {
          repository = "${cfg.destination}/${name}";
          password-file = "${state}/keys/${name}";
          no-cache = true;
        };
      };
    }) groups;

    systemd.tmpfiles.rules = [ "d ${notices} 0755 root root -" ] ++ lib.optionals cfg.phone.enable [
      "d ${phoneOutbox} 0750 root ${phoneGroup} -"
      "d ${phoneOutbox}/.stfolder 0750 root ${phoneGroup} -"
    ];
    systemd.mounts = lib.optionals cfg.phone.enable [
      {
        description = "Read-only view of the existing Rustic personal repository for Syncthing";
        what = "${cfg.destination}/personal";
        where = phoneRepository;
        type = "none";
        options = "bind,ro,nosuid,nodev,noexec";
        after = [ "phoenix-backup-initial.service" ];
        before = [ "umount.target" ];
        conflicts = [ "umount.target" ];
        unitConfig = {
          DefaultDependencies = false;
          AssertPathExists = "${state}/status/phone-mirror";
          AssertPathIsSymbolicLink = "!${phoneRepository}";
          AssertDirectoryNotEmpty = "!${phoneRepository}";
        };
      }
    ];
    systemd.services = {
      phoenix-backup-daily = job "daily";
      phoenix-backup-weekly = job "weekly";
      phoenix-backup-full = job "full";
      phoenix-backup-initial = job "initial";
      "phoenix-backup-failed@" = notifier "%i";
      phoenix-backup-warnings = notifier "warnings";
    } // lib.optionalAttrs cfg.phone.enable {
      syncthing-init.serviceConfig.ExecStartPre = linkPhoneShare;
    };
    systemd.paths.phoenix-backup-warnings = {
      wantedBy = [ "multi-user.target" ];
      pathConfig.PathChanged = "${notices}/warnings";
    };
    systemd.timers = {
      phoenix-backup-daily = calendar "daily" cfg.daily;
      phoenix-backup-weekly = calendar "weekly" cfg.weekly;
      phoenix-backup-full = calendar "full" cfg.full;
      phoenix-backup-initial = {
        wantedBy = [ "timers.target" ];
        restartTriggers = [ runtime runner ];
        timerConfig.OnActiveSec = "45s";
      };
    };
  };
}
