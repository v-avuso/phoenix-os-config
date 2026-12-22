{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
let
  addonDir = config.phoenix.wow.retailAddonDirectory;
  foreverAddonDir = config.phoenix.wow.foreverAddonDirectory;
  wowUp =
    (import inputs.nixpkgs-unstable {
      system = pkgs.stdenv.hostPlatform.system;
      config.allowUnfreePredicate = package: lib.getName package == "wowup-cf";
    }).wowup-cf;
  toolkit = pkgs.runCommand "phoenix-wow-toolkit" { } ''
    mkdir -p "$out"
    cp -r ${./AddOns/PhoenixWoWToolkit} "$out/PhoenixWoWToolkit"
  '';
  toolkitDeploy = pkgs.writeShellApplication {
    name = "phoenix-wow-toolkit-deploy";
    runtimeInputs = [
      pkgs.python3
      pkgs.util-linux
      pkgs.coreutils
    ];
    text = ''
      wow_state="''${XDG_STATE_HOME:-$HOME/.local/state}/phoenix-wow"
      mkdir -p "$wow_state"
      exec 9>"$wow_state/lock"
      flock -w 60 9
      exec python3 ${./deploy-toolkit.py} "$@"
    '';
  };
  tsmApp = import ./tsm-app.nix { inherit pkgs; };
  tsmForeground = pkgs.writeShellApplication {
    name = "wow-tsm";
    runtimeInputs = [
      tsmApp
      pkgs.libnotify
    ];
    text = ''
      tsm-app "$@" || {
        status=$?
        if [[ "$status" != 75 ]]; then exit "$status"; fi
        notify-send --app-name="TSM" "TSM is already running" "Open TSM from its system tray icon."
      }
    '';
  };
  tsmDesktop = pkgs.makeDesktopItem {
    name = "tsm-app";
    desktopName = "TSM Desktop App";
    exec = "${tsmForeground}/bin/wow-tsm";
    categories = [ "Game" ];
    terminal = false;
  };
  wowGame = pkgs.writeShellApplication {
    name = "wow-game-running";
    runtimeInputs = [ pkgs.procps pkgs.coreutils pkgs.gnugrep ];
    text = builtins.readFile ./wow-processes.sh + "\nwow_game_running";
  };
  tsmSession = pkgs.writeShellApplication {
    name = "wow-tsm-session";
    runtimeInputs = [ tsmApp pkgs.procps pkgs.coreutils pkgs.gnugrep ];
    text = builtins.readFile ./wow-processes.sh + builtins.readFile ./tsm-session.sh;
  };
  tsmRecover = pkgs.writeShellApplication {
    name = "wow-tsm-recover";
    runtimeInputs = [ wowGame pkgs.systemd ];
    text = ''
      if wow-game-running; then
        systemctl --user start --no-block wow-tsm-session.service
      else
        status=$?
        [[ "$status" == 1 ]] || exit "$status"
      fi
    '';
  };
  addonPatchManifest = pkgs.writeText "wow-addon-patches.json" (
    builtins.toJSON (lib.filterAttrs (_: command: command != [ ]) ({
      OPie = [
        "${pkgs.python3}/bin/python3"
        "${./AddOns/PhoenixWoWToolkit/features/opie-center-release/stage-opie.py}"
      ];
      ElvUI_ToxiUI = [
        "${pkgs.python3}/bin/python3"
        "${./patchers/toxiui-damage-meter.py}"
      ];
      WorldQuestTracker = [
        "${pkgs.python3}/bin/python3"
        "${./patchers/worldquesttracker-race-minimap.py}"
      ];
    } // config.phoenix.wow.extraAddonPatchers))
  );
  battleNet = pkgs.writeShellApplication {
    name = "wow-battlenet";
    runtimeInputs = [
      pkgs.lutris-free
      pkgs.systemd
      pkgs.python3
      pkgs.coreutils
      pkgs.util-linux
      pkgs.libnotify
    ];
    text = ''
      wow_state="''${XDG_STATE_HOME:-$HOME/.local/state}/phoenix-wow"
      if ! { mkdir -p "$wow_state" &&
        flock -w 2 "$wow_state/lock" python3 ${./apply-addon-patches.py} ${lib.escapeShellArg addonDir} ${addonPatchManifest} ${wowGame}/bin/wow-game-running; }; then
        notify-send --app-name="Phoenix WoW" "Add-on patches skipped" "Patch preflight could not complete." || true
      fi
      systemctl --user start --no-block wow-tsm-session.service || true
      exec env LUTRIS_SKIP_INIT=1 lutris lutris:rungameid/1
    '';
  };
  battleNetDesktop = pkgs.makeDesktopItem {
    name = "net.lutris.battlenet-1";
    desktopName = "Battle.net";
    icon = "lutris_battlenet";
    exec = "${pkgs.systemd}/bin/systemd-run --user --scope --quiet -- ${battleNet}/bin/wow-battlenet";
    categories = [ "Game" ];
    terminal = false;
  };
  profileBaseline = pkgs.writeText "instawow-retail-profile.json" (
    builtins.toJSON {
      profile = "phoenix-retail";
      addon_dir = addonDir;
    }
  );
  foreverProfileBaseline = pkgs.writeText "instawow-forever-profile.json" (
    builtins.toJSON {
      profile = "phoenix-forever";
      addon_dir = foreverAddonDir;
      flavour_override = "forever_classic";
    }
  );
  # Preserve upstream metadata while selecting the verified native backend.
  wowUpDesktop = pkgs.runCommand "wowup-cf-wayland-desktop" { } ''
    mkdir -p "$out"
    cp ${wowUp}/share/applications/wowup-cf.desktop "$out/wowup-cf.desktop"
    substituteInPlace "$out/wowup-cf.desktop" \
      --replace-fail 'Exec=wowup-cf --no-sandbox %U' \
      'Exec=${wowUp}/bin/wowup-cf --no-sandbox --ozone-platform=wayland %U'
  '';
  settingsWriter = config.home-manager.users.${user.name}.phoenix.mutableSettings.writer;
  click = pkgs.python3.pkgs.click.overridePythonAttrs {
    version = "8.4.1";
    src = pkgs.fetchPypi {
      pname = "click";
      version = "8.4.1";
      sha256 = "15iyipl8nbs5wn7byz9z9v3na041vvq4niag5p1l2syzxlrmd2wi";
    };
  };
  # Keep the system lock unchanged; patch bounded ZIP probes in the pinned release.
  instawow = pkgs.instawow.overrideAttrs (old: {
    version = "7.3.0";
    src = pkgs.fetchFromGitHub {
      owner = "layday";
      repo = "instawow";
      tag = "v7.3.0";
      hash = "sha256-NJDx1eUj+0Vq61lmR0y8R+H6sV8ajUFIpBrWzw2vATA=";
    };
    patches = (old.patches or [ ]) ++ [
      ./patches/instawow-bounded-ranges.patch
      ./patches/instawow-warn-only.patch
    ];
    nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.python3.pkgs.versioningit ];
    # GitHub archives omit Git metadata; versioningit supports an explicit fallback.
    postPatch = ''
      cp ${./tests/test_instawow_ranges.py} tests/phoenix_ranges_fixture.py
      cat > tests/test_phoenix_ranges.py <<'EOF'
      def test_phoenix_regressions():
          import unittest
          from . import phoenix_ranges_fixture
          suite = unittest.defaultTestLoader.loadTestsFromModule(phoenix_ranges_fixture)
          assert unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful()
      EOF
      cat >> pyproject.toml <<'EOF'
      [tool.versioningit]
      default-version = "7.3.0"
      EOF
    '';
    # Upstream raises lower bounds beyond the locked packages. Exercise the
    # unchanged dependencies with upstream and real catalogue/release checks.
    pythonRelaxDeps = [
      "aiohttp"
      "rapidfuzz"
      "yarl"
    ];
    propagatedBuildInputs =
      builtins.filter (p: (p.pname or "") != "click") old.propagatedBuildInputs
      ++ [
        click
        pkgs.python3.pkgs.wcwidth
      ];
    nativeCheckInputs = [
      pkgs.python3.pkgs.pytestCheckHook
      pkgs.python3.pkgs.anyio
    ];
    doCheck = true;
    pytestFlags = [
      "tests/test_catalogue_search.py"
      "tests/test_source__github.py"
      "tests/test_phoenix_ranges.py"
      "tests/test_config.py"
      "tests/test_wow_installations.py"
    ];
  });
  wowAddons = pkgs.writeShellApplication {
    name = "wow-addons";
    runtimeInputs = [
      instawow
      pkgs.util-linux
      pkgs.jq
      pkgs.iproute2
      pkgs.procps
      pkgs.coreutils
    ];
    text = ''
      wow_state="''${XDG_STATE_HOME:-$HOME/.local/state}/phoenix-wow"
      mkdir -p "$wow_state"
      exec 9>"$wow_state/lock"
      flock -w 3600 9
      wow_sync() {
        while IFS= read -r addon; do
          installed=$(instawow -v -p phoenix-retail list --format json "$addon") || return "$?"
          if [[ $(jq length <<< "$installed") == 0 ]]; then
            instawow -v -p phoenix-retail install "$addon" || return "$?"
          fi
        done < <(jq -r '.[]' ${./wow-addons.json})
      }
      ${builtins.readFile ./forever-sync.sh}
      if [[ "''${1:-}" == sync ]]; then
        wow_sync
      elif [[ "''${1:-}" == sync-forever ]]; then
        wow_sync_forever ${./wow-addons-forever.json}
      elif [[ "''${1:-}" == scheduled-update ]]; then
        wow_manifest=${./wow-addons-forever.json}
        wow_retail_enabled=${lib.boolToString config.phoenix.wow.updates.retail.enable}
        wow_forever_enabled=${lib.boolToString config.phoenix.wow.updates.forever.enable}
        export INSTAWOW_WARN_ONLY_ADDONS=${lib.escapeShellArg (builtins.toJSON config.phoenix.wow.updates.warnOnlyAddons)}
        export TZDIR=${pkgs.tzdata}/share/zoneinfo
        shift
        if [[ $# != 0 && ( $# != 1 || $1 != --force ) ]]; then
          echo 'Usage: wow-addons scheduled-update [--force]' >&2
          exit 2
        fi
        ${builtins.readFile ./scheduled-update.sh}
      else
        exec instawow -v -p phoenix-retail "$@"
      fi
    '';
  };
in
{
  options.phoenix.wow = {
    enable = lib.mkEnableOption "World of Warcraft add-ons, updates and companion apps";
    retailAddonDirectory = lib.mkOption {
      type = lib.types.strMatching "/.+";
      default = "${user.homeDirectory}/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns";
      description = "Existing WoW Retail AddOns directory shared by toolkit deployment and instawow; never created by toolkit activation.";
    };
    foreverAddonDirectory = lib.mkOption {
      type = lib.types.strMatching "/.+";
      default = "${user.homeDirectory}/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns";
      description = "Existing WoW Forever AddOns directory for its separate InstaWoW profile.";
    };
    updates = {
      retail.enable = lib.mkEnableOption "scheduled Retail add-on updates" // {
        default = true;
      };
      forever.enable = lib.mkEnableOption "scheduled Forever add-on updates" // {
        default = true;
      };
      warnOnlyAddons = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Package source URIs whose instawow errors count as warnings during scheduled updates.";
      };
    };
    extraAddonPatchers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      default = { };
      description = "Retail addon folder names mapped to patch commands that receive the live source and staging destination.";
    };
    toolkit.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Deploy Phoenix WoW Toolkit; disabling removes only its recognized Nix-store symlink on activation.";
    };
  };
  config = lib.mkIf config.phoenix.wow.enable {
    system.build.phoenixWowToolkit = toolkit;
    nixpkgs.config.allowUnfreePackages = [ "wowup-cf" ];
    environment.systemPackages = [
      wowUp
      instawow
      wowAddons
      tsmApp
      tsmForeground
      tsmDesktop
      battleNet
    ];
    home-manager.users.${user.name} = { lib, ... }: {
      # Native Wine Wayland windows lack Caelestia's steam_app_default game tag.
      phoenix.gameWindows.extraClasses = [ "wow.exe" ];
      # The 240 Hz centre monitor; WoW must never follow the mouse elsewhere.
      phoenix.gameWindows.wowMonitor = "HDMI-A-2";
      home.activation.wowToolkit = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${toolkitDeploy}/bin/phoenix-wow-toolkit-deploy ${lib.escapeShellArg addonDir} ${lib.optionalString config.phoenix.wow.toolkit.enable "${toolkit}/PhoenixWoWToolkit"}
        run ${toolkitDeploy}/bin/phoenix-wow-toolkit-deploy ${lib.escapeShellArg foreverAddonDir} ${lib.optionalString config.phoenix.wow.toolkit.enable "${toolkit}/PhoenixWoWToolkit"}
      '';
      # Preserve the existing Lutris entry and its ID; HM backs up the old file.
      xdg.dataFile."applications/net.lutris.battlenet-1.desktop".source =
        "${battleNetDesktop}/share/applications/net.lutris.battlenet-1.desktop";
      xdg.dataFile."applications/wowup-cf.desktop".source = "${wowUpDesktop}/wowup-cf.desktop";
      systemd.user.services.wow-tsm-session = {
        Unit.Description = "TSM companion for the Battle.net / WoW session";
        Service = {
          ExecStart = "${tsmSession}/bin/wow-tsm-session";
          KillMode = "control-group";
          TimeoutStopSec = 15;
        };
      };
      systemd.user.services.wow-tsm-recover = {
        Unit.Description = "Recover the TSM companion after a late or direct WoW launch";
        Service = {
          Type = "oneshot";
          ExecStart = "${tsmRecover}/bin/wow-tsm-recover";
        };
      };
      systemd.user.timers.wow-tsm-recover = {
        Unit.Description = "Check for a running WoW session";
        Timer = {
          OnStartupSec = "10s";
          OnUnitActiveSec = "10s";
          AccuracySec = "1s";
        };
        Install.WantedBy = [ "timers.target" ];
      };
      # Native OAuth configuration also rewrites the selected profile. Reuse the
      # existing writer to migrate the old store symlink without touching its DB.
      home.activation.wowProfile = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        ${settingsWriter} reassert ${profileBaseline} "${user.homeDirectory}/.config/instawow/profiles/phoenix-retail/config.json" object
        ${settingsWriter} reassert ${foreverProfileBaseline} "${user.homeDirectory}/.config/instawow/profiles/phoenix-forever/config.json" object
      '';
      systemd.user.services.wow-addons-update = {
        Unit = {
          Description = "Update managed WoW Retail and Forever add-ons";
          OnFailure = [ "wow-addons-update-notify.service" ];
          # A persistent timer can start the oneshot during Home Manager's reload.
          # Let that run finish without making activation wait on provider traffic.
          X-SwitchMethod = "keep-old";
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${wowAddons}/bin/wow-addons scheduled-update";
          TimeoutStartSec = "2h";
          UMask = "0077";
          StandardOutput = "journal";
          StandardError = "journal";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = "tmpfs";
          CacheDirectory = "instawow";
          CacheDirectoryMode = "0700";
          StateDirectory = "instawow phoenix-wow";
          StateDirectoryMode = "0700";
          BindPaths =
            lib.optional config.phoenix.wow.updates.retail.enable "\"${addonDir}\""
            ++ lib.optional config.phoenix.wow.updates.forever.enable "\"${foreverAddonDir}\""
            ++ [
              "%h/.config/instawow"
              "%h/.cache/instawow"
              "%h/.local/state/instawow"
              "%h/.local/state/phoenix-wow"
            ];
          ReadWritePaths =
            lib.optional config.phoenix.wow.updates.retail.enable "\"${addonDir}\""
            ++ lib.optional config.phoenix.wow.updates.forever.enable "\"${foreverAddonDir}\""
            ++ [
              "%h/.config/instawow"
              "%h/.cache/instawow"
              "%h/.local/state/instawow"
              "%h/.local/state/phoenix-wow"
            ];
        };
      };
      systemd.user.services.wow-addons-update-notify = {
        Unit.Description = "Notify about a terminal WoW add-on update failure";
        Service = {
          Type = "oneshot";
          ExecStart = ''${pkgs.libnotify}/bin/notify-send --app-name="WoW add-ons" --urgency=normal "WoW add-on update failed" "See journalctl --user -u wow-addons-update.service for details."'';
          NoNewPrivileges = true;
          ProtectSystem = "strict";
        };
      };
      systemd.user.timers.wow-addons-update =
        lib.mkIf (config.phoenix.wow.updates.retail.enable || config.phoenix.wow.updates.forever.enable)
          {
            Unit.Description = "Daily WoW add-on updates with startup and hourly catch-up";
            Timer = {
              OnCalendar = [
                "*-*-* 05:00:00 Europe/Berlin"
                "*-*-* *:15:00 Europe/Berlin"
              ];
              OnStartupSec = "2min";
              Persistent = true;
              AccuracySec = "1min";
            };
            Install.WantedBy = [ "timers.target" ];
          };
    };
  };
}
