{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.phoenix.timewall;
  timewall = cfg.package;
  caelestiaCli = cfg.caelestia;
  timewallCli = "${timewall}/bin/timewall";
  python = "${pkgs.python3}/bin/python3";

  helper = pkgs.writeText "phoenix-timewall-helper.py" (builtins.readFile ./helper.py);

  blackFallback =
    pkgs.runCommand "phoenix-timewall-black.png"
      {
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        ${python} - "$out" <<'PY'
        import struct
        import sys
        import zlib

        def chunk(kind, payload):
            return (struct.pack(">I", len(payload)) + kind + payload
                    + struct.pack(">I", zlib.crc32(kind + payload) & 0xffffffff))

        width, height = 3840, 2160
        row = b"\x00" + b"\x00\x00\x00\xff" * width
        image = b"\x89PNG\r\n\x1a\n"
        image += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
        image += chunk(b"IDAT", zlib.compress(row * height, 9))
        image += chunk(b"IEND", b"")
        with open(sys.argv[1], "wb") as output:
            output.write(image)
        PY
      '';

  timewallConfig = (pkgs.formats.toml { }).generate "phoenix-timewall-config.toml" {
    daemon.update_interval_seconds = 600;
    geoclue.enable = false;
    setter = {
      command = [
        python
        helper
        "set-wallpaper"
        caelestiaCli
        "${blackFallback}"
        "%f"
      ];
      quiet = false;
      overlap = 0;
    };
  };

  timewallStart = pkgs.writeShellScript "phoenix-timewall-start" ''
    exec ${python} ${helper} start \
      ${lib.escapeShellArgs [
        timewallCli
        cfg.wallpaper
        caelestiaCli
        (toString blackFallback)
      ]}
  '';

  themeSync = pkgs.writeShellScript "phoenix-timewall-theme-sync" ''
    exec ${python} ${helper} sync-theme \
      ${lib.escapeShellArgs [
        caelestiaCli
      ]}
  '';

  sessionTarget = "hyprland-session.target";
  themeService = "phoenix-timewall-theme.service";

  sessionBoundUnit = {
    PartOf = [ sessionTarget ];
    BindsTo = [ sessionTarget ];
    After = [ sessionTarget ];
  };
in
{
  options.phoenix.timewall = {
    package = lib.mkOption {
      type = lib.types.package;
      description = "Timewall package.";
    };
    caelestia = lib.mkOption {
      type = lib.types.str;
      default = "caelestia";
      description = "Caelestia command that sets wallpaper and colours.";
    };
    # A string, so evaluation and builds do not depend on this external file.
    wallpaper = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Pictures/Wallpapers/futuristic-city.heic";
      defaultText = "~/Pictures/Wallpapers/futuristic-city.heic";
      description = "Dynamic HEIC wallpaper, not part of Phoenix. Black is used while it is missing.";
    };
  };

  config = {
    home.packages = [ timewall ];

    xdg.configFile."timewall/config.toml".source = timewallConfig;

    systemd.user.services.phoenix-timewall = {
      Unit = sessionBoundUnit // {
        Description = "Timewall dynamic wallpaper for Caelestia";
      };
      Service = {
        Type = "simple";
        ExecStart = "${timewallStart}";
        # Timewall stores the daemon PID here. systemd removes this private
        # per-run directory on stop, so restarts cannot inherit stale PID state.
        RuntimeDirectory = "phoenix-timewall";
        RuntimeDirectoryMode = "0700";
        Environment = [
          "TIMEWALL_CONFIG_DIR=${config.xdg.configHome}/timewall"
          "TIMEWALL_RUNTIME_DIR=%t/phoenix-timewall"
        ];
        Restart = "no";
        TimeoutStopSec = 15;
      };
      Install.WantedBy = [ sessionTarget ];
    };

    systemd.user.services.phoenix-timewall-theme = {
      Unit = sessionBoundUnit // {
        Description = "Apply Caelestia dark mode at session start";
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${themeSync}";
        Restart = "no";
      };
      Install.WantedBy = [ sessionTarget ];
    };
  };
}
