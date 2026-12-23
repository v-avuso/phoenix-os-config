{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:

let
  runtimePkgs = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  app = inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop.override {
    withGnomeSearchProvider = false;
  };
  inherit (config.phoenix.claudeDesktop) browser updateAfter;
  desktopFile = "com.anthropic.Claude.desktop";
  state = "/var/lib/claude-desktop";
  versions =
    pkgs.runCommandLocal "claude-desktop-versions" { nativeBuildInputs = [ pkgs.shellcheck ]; }
      ''
        shellcheck ${./versions.sh} ${./start-test.sh}
        install -Dm755 ${./versions.sh} $out/versions.sh
        install -Dm755 ${./start-test.sh} $out/start-test.sh
      '';
  rollback = pkgs.writeShellScriptBin "phoenix-claude-rollback" ''
    case "''${1:-}" in
      "") action=rollback ;;
      --undo) action=undo ;;
      *) echo "Usage: phoenix-claude-rollback [--undo]" >&2; exit 2 ;;
    esac
    export PATH=${lib.makeBinPath [ pkgs.coreutils config.nix.package pkgs.util-linux ]}
    export STATE=${state} DECLARED=${app}
    exec ${pkgs.runtimeShell} ${versions}/versions.sh "$action"
  '';
  launcher = pkgs.writeShellScript "claude-desktop-launch" ''
    # Desktop Code downloads its own generic Linux executable. Supply its ELF
    # interpreter privately while retaining the native session and user PATH.
    interpreter="$(${lib.getExe' pkgs.coreutils "readlink"} -e /lib64/ld-linux-x86-64.so.2)"
    if [ -z "$interpreter" ]; then
      echo "Claude Desktop: cannot resolve the host ELF interpreter" >&2
      exit 1
    fi
    export NIXOS_OZONE_WL=1
    # Claude narrows PATH before xdg-open runs. Firefox lives in Home Manager.
    ${lib.optionalString (browser != null) "export BROWSER=${lib.getExe browser}"}
    # Nightly updates put newer versions there; the version of this build always works too.
    app=${state}/current/bin/claude-desktop
    [ -x "$app" ] || app=${lib.getExe app}
    exec ${lib.getExe pkgs.bubblewrap} \
      --bind / / --dev-bind /dev /dev \
      --ro-bind ${runtimePkgs.stdenv.cc.bintools.dynamicLinker} "$interpreter" \
      -- "$app" --password-store=gnome-libsecret "$@"
  '';
  desktop = pkgs.symlinkJoin {
    name = "claude-desktop-${app.version}";
    paths = [ app ];
    postBuild = ''
      rm "$out/bin/claude-desktop" "$out/share/applications/${desktopFile}"
      ln -s ${launcher} "$out/bin/claude-desktop"
      substitute ${app}/share/applications/${desktopFile} "$out/share/applications/${desktopFile}" \
        --replace-fail ${lib.getExe app} "$out/bin/claude-desktop"
    '';
    inherit (app) meta;
  };
in
{
  options.phoenix.claudeDesktop = {
    browser = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "Browser that opens links from Claude; null leaves the choice to xdg-open.";
    };
    updateAfter = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "nightly.service";
      description = "Service that each time also starts the update of Claude, which waits for its end; null updates only by hand.";
    };
  };

  imports = [ inputs.claude-desktop.nixosModules.default ];

  config = {
    nixpkgs.config.allowUnfreePackages = [ "claude-desktop" ];

    programs.claude-desktop = {
      enable = true;
      package = desktop;
      cowork = {
        enable = true;
        users = [ user.name ];
      };
    };

    environment.systemPackages = [ rollback ];

    phoenix.desktopNotice.failures.claude-desktop-update = "New Claude version skipped, the current one stays";
    systemd.services.claude-desktop-update = {
      description = "Prepare the newest Claude Desktop for its next launch";
      # Ordering alone: this also runs when the other service fails.
      after = lib.optional (updateAfter != null) updateAfter;
      wantedBy = lib.optional (updateAfter != null) updateAfter;
      restartIfChanged = false;
      path = [
        config.nix.package
      ]
      ++ (with pkgs; [
        bash
        bubblewrap
        curl
        dbus
        dpkg
        gawk
        gnupg
        imagemagick
        jq
        util-linux
        xvfb-run
        xwd
        xwininfo
      ]);
      environment = {
        STATE = state;
        DECLARED = app;
        PACKAGING = inputs.claude-desktop.outPath;
        NIXPKGS = builtins.toJSON {
          type = "github";
          owner = "NixOS";
          repo = "nixpkgs";
          inherit (inputs.nixpkgs-unstable) rev narHash;
        };
        BUILD = ./build.nix;
        START_TEST = "${versions}/start-test.sh";
        DBUS_CONFIG = "${pkgs.dbus}/share/dbus-1/session.conf";
        SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
      };
      serviceConfig = {
        Type = "oneshot";
        User = user.name;
        Group = "users";
        ExecStart = "${pkgs.runtimeShell} ${versions}/versions.sh update";
        StateDirectory = "claude-desktop";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = "tmpfs";
        Nice = 19;
        MemoryMax = "6G";
        TimeoutStartSec = "1h";
      };
    };

    home-manager.users.${user.name}.xdg.mimeApps = {
      defaultApplications."x-scheme-handler/claude" = [ desktopFile ];
      associations.added."x-scheme-handler/claude" = [ desktopFile ];
    };
  };
}
