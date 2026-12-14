{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # Pinned upstream plus one local patch (see the patch catalog): saved title
  # identities let same-class windows return to their own workspaces, and
  # splash superseding during layout restore is limited to listed classes so
  # a browser restoring several windows never loses one.
  package = pkgs.rustPlatform.buildRustPackage {
    pname = "hypr-persist";
    version = "0.1.2";
    src = inputs.hypr-persist;
    cargoLock.lockFile = inputs.hypr-persist + "/Cargo.lock";
    patches = [ ../../config/update-patches/hypr-persist/window-identity-splash-allowlist.patch ];
    nativeBuildInputs = [
      pkgs.python3
      pkgs.mold
    ];
    postPatch = ''
      cat ${./tests/hypr-persist-resolver.rs} >> src/resolver/mod.rs
    '';
    preCheck = ''
      ${pkgs.python3}/bin/python3 ${./tests/hypr-persist-source.py} .
    '';
    doCheck = true;
    meta = {
      description = "Event-driven Hyprland application and workspace persistence";
      homepage = "https://github.com/ngamber/hypr-persist";
      license = lib.licenses.bsd3;
      mainProgram = "hypr-persist";
      platforms = lib.platforms.linux;
    };
  };
  # Fresh private state; never import or reconcile someone else's executable
  # session data. Upstream appends /sessions and atomically saves last.toml.
  stateDirectory = "${config.xdg.stateHome}/phoenix-hypr-persist";
  settings = {
    general = {
      save_interval = 120;
      session_dir = stateDirectory;
      restore_on_start = true;
      per_window_launch = true;
      restore_geometry = true;
      restore_layout = true;
    };
    rules.identity = config.phoenix.hyprPersist.identity;
    # Discord opens a transient splash window; every other class keeps all of
    # its windows during layout restore.
    rules.splash_supersede = [ "discord" ];
    rules.exclude = [
      "^xdg-desktop-portal.*$"
      "^org\\.kde\\.polkit.*$"
      "^polkit-gnome-authentication-agent-1$"
      "^org\\.gnome\\.PolicyKit1$"
      "^quickshell$"
      "^caelestia([.-].*)?$"
      "^hyprpicker$"
    ];
    # Both main apps remain restorable. Exact supported overrides prevent the
    # /proc fallback from launching a sandbox's bare Electron executable.
    # Current-system paths keep remembered commands valid across deployments.
    overrides = {
      codex-desktop = "/run/current-system/sw/bin/codex-desktop";
      codex-desktop-sandboxed = "/run/current-system/sw/bin/codex-desktop-sandboxed";
    };
  };
  configuration = (pkgs.formats.toml { }).generate "phoenix-hypr-persist.toml" settings;
in
{
  options.phoenix.hyprPersist.identity = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = { };
    example = {
      firefox = "^\\[(\\w+)\\] ";
    };
    description = ''
      Window class to regex extracting a stable window identity from its title
      (first capture group, else the whole match). Restore returns windows
      with a saved identity to that identity's workspace.
    '';
  };

  config = {
    home.packages = [ package ];
    systemd.user.services.hypr-persist = {
      Unit = {
        Description = "Restore and persist Hyprland applications and workspaces";
        Documentation = [ "https://github.com/ngamber/hypr-persist" ];
        PartOf = [ "hyprland-session.target" ];
        BindsTo = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
        ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
      };
      Service = {
        Type = "simple";
        UMask = "0077";
        ExecStartPre = "${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg stateDirectory}";
        ExecStart = "${package}/bin/hypr-persist --config ${configuration}";
        # Native SIGTERM performs the final save; an independent ExecStop saver
        # would race upstream's shared temporary filename. Avoid restore loops.
        Restart = "no";
        TimeoutStopSec = 30;
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
