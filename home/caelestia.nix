{
  config,
  inputs,
  nixosConfig,
  lib,
  pkgs,
  phoenixKandoHyprLua,
  phoenixAgentGuiHyprLua ? "",
  phoenixWorkspacesHyprLua,
  phoenixGameWindowsHyprLua,
  ...
}:

let
  dots = inputs.caelestia-dots;
  system = pkgs.stdenv.hostPlatform.system;
  hyprlandPackages = (import ../config/desktop-packages.nix { inherit inputs pkgs; }).hyprland;
  desktopScale = import ../config/desktop-scale.nix;
  # Center monitor: Hyprland falls back to its preferred 60 Hz mode when the
  # 4K high-refresh modes fail on resume from standby; see ./refresh-guard.
  centerMonitor = {
    output = "HDMI-A-2";
    mode = "3840x2160@240";
  };
  # The CLI owns palette generation. Its custom patchPhase skips the standard
  # patch hooks, so append explicitly and use this same CLI in both launch paths.
  caelestiaCli =
    inputs.caelestia-shell.inputs.caelestia-cli.packages.${system}.default.overrideAttrs
      (old: {
        # Structured attrs keep upstream's VCS version as a shell variable.
        # Export its existing value for Hatch without replacing version policy.
        preBuild = (old.preBuild or "") + ''
          export SETUPTOOLS_SCM_PRETEND_VERSION
        '';
        patchPhase = old.patchPhase + ''
          patch -p1 < ${../config/update-patches/caelestia-cli/caelestia-gtk-thunar.patch}
        '';
      });
  # The wrapper copies a private unwrapped build, so patch the source and call
  # upstream's recipe with the arguments Caelestia's flake passes.
  quickshellInput = inputs.caelestia-shell.inputs.quickshell;
  quickshell =
    inputs.nixpkgs-unstable.legacyPackages.${system}.callPackage
      "${
        pkgs.applyPatches {
          name = "quickshell-source";
          src = quickshellInput;
          patches = [ ../config/update-patches/quickshell/quickshell-hyprland-stale-workspace.patch ];
        }
      }/default.nix"
      {
        gitRev = quickshellInput.rev;
        withX11 = false;
        withI3 = false;
      };
  caelestiaShell =
    (inputs.caelestia-shell.packages.${system}.with-cli.override {
      caelestia-cli = caelestiaCli;
      inherit quickshell;
    }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [
          ../config/update-patches/caelestia-shell/caelestia-u2f-lock.patch
          ../config/update-patches/caelestia-shell/caelestia-idle-command.patch
          ../config/update-patches/caelestia-shell/caelestia-audio-popout.patch
        ];
        postPatch = (old.postPatch or "") + ''
          cp ${./idle/BlankScreen.qml} modules/BlankScreen.qml
          substituteInPlace assets/pam.d/u2f \
            --replace-fail '@PAM_U2F_SO@' '${pkgs.pam_u2f}/lib/security/pam_u2f.so'
        '';
      });

  # Stop while the compositor still has clients: upstream SIGTERM saves their
  # final state before graceful shutdown starts closing applications.
  logout = pkgs.writeShellScript "phoenix-hyprland-logout" ''
    ${pkgs.systemd}/bin/systemctl --user stop hypr-persist.service || exit $?
    exec ${pkgs.hyprshutdown}/bin/hyprshutdown --vt 1
  '';
  # Reboot and power-off otherwise race the compositor: the final save then
  # cannot query Hyprland and keeps up to one save interval of stale state.
  # Never block the power action on a failed save.
  savedPowerAction =
    action:
    pkgs.writeShellScript "phoenix-${action}" ''
      ${pkgs.systemd}/bin/systemctl --user stop hypr-persist.service || true
      exec ${pkgs.systemd}/bin/systemctl ${action}
    '';

  caelestiaSettings = {
    # Three percentage points per scroll step; keep equal to volumeStep below.
    services.audioIncrement = 0.03;
    # Five-number groups align with the monitor-owned ranges below. The shell's
    # unoccupied mode displays all slots in the active group, including empty ones.
    bar.workspaces = {
      shown = 5;
      perMonitor = true;
      showUnoccupied = true;
    };
    # Upstream's default list with audio enabled; its popout switches devices and
    # volume. "battery" stays: without one it is the power-profile switch, and
    # amd_pstate applies those profiles on this desktop CPU.
    bar.statusIcons =
      map
        (id: {
          inherit id;
          enabled =
            !(builtins.elem id [
              "microphone"
              "kbLayout"
            ]);
        })
        [
          "lockStatus"
          "audio"
          "microphone"
          "kbLayout"
          "network"
          "bluetooth"
          "battery"
        ];
    # Prefer the contained entry without renaming it or favouriting Native.
    # Query ordering still depends on Caelestia's fuzzy match/frequency score.
    launcher.favouriteApps = [ "codex-desktop-sandboxed" ];
    # Caelestia's upstream idle defaults lock after 180 seconds. Phoenix
    # handles display blanking separately; do not lock or power off outputs.
    general.idle = {
      lockBeforeSleep = true;
      timeouts = [
        {
          timeout = 300;
          idleAction = "phoenix-blank";
          returnAction = "phoenix-restore";
        }
      ];
    };

    session.commands.logout = [
      "${hyprlandPackages.hyprland}/bin/hyprctl"
      "dispatch"
      "hl.dsp.exec_cmd('${logout}')"
    ];
    session.commands.reboot = [ "${savedPowerAction "reboot"}" ];
    session.commands.shutdown = [ "${savedPowerAction "poweroff"}" ];
  };

  caelestiaShellBaseline = pkgs.writeText "caelestia-shell-baseline.json" (
    builtins.toJSON caelestiaSettings + "\n"
  );
  caelestiaSettingsWriter = import ./mutable-json-settings/default.nix { inherit pkgs; };
  blank = pkgs.writeShellScriptBin "blank" ''
    usage() {
      echo "usage: blank [off|focus]" >&2
      exit 2
    }
    [ "$#" -le 1 ] || usage
    case "''${1:-}" in
      "") exec ${caelestiaCli}/bin/caelestia shell blank activate ;;
      off) exec ${caelestiaCli}/bin/caelestia shell blank restore ;;
      focus) exec ${caelestiaCli}/bin/caelestia shell blank focus ;;
      *) usage ;;
    esac
  '';
  # NixOS owns GeoClue. Use the maintained KDE Polkit agent in Caelestia too:
  # its Cancel path remains connected while PAM emits biometric/PIN messages.
  caelestiaDots = pkgs.stdenvNoCC.mkDerivation {
    pname = "caelestia-dots-phoenix";
    version = inputs.caelestia-dots.lastModifiedDate or "locked";
    src = dots;
    dontBuild = true;

    postPatch = ''
      # Discord belongs to ordinary workspaces; retain routing for other clients.
      substituteInPlace hypr/hyprland/rules.lua \
        --replace-fail '"discord|equibop|vesktop"' '"equibop|vesktop"'
      substituteInPlace hypr/hyprland/execs.lua \
        --replace-fail '"/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"' '"${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1"' \
        --replace-fail 'hl.exec_cmd("/usr/lib/geoclue-2.0/demos/agent")' '-- GeoClue agent is managed by NixOS.' \
        --replace-fail 'hl.exec_cmd("caelestia shell -d")' 'hl.exec_cmd("${pkgs.dbus}/bin/dbus-update-activation-environment --systemd DISPLAY HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE && ${pkgs.systemd}/bin/systemctl --user stop hyprland-session.target && ${pkgs.systemd}/bin/systemctl --user start hyprland-session.target")'
    '';

    installPhase = ''
      mkdir -p "$out"
      cp -r . "$out/"
    '';
  };

  hyprVars = {
    # Media keys and keyboard knobs use wpctl independently of shell scrolling.
    volumeStep = 3;
    # Keep the sleep shortcut explicit and suspend-only. Caelestia's launcher
    # action remains upstream-configured independently.
    kbSleep = "SUPER + SHIFT + L";
    sleepGestureCmd = "systemctl suspend";
    # Nixpkgs' Sweet cursor theme is case-sensitive; upstream's lowercase
    # default otherwise fails to identify the installed theme.
    cursorTheme = "Sweet-cursors";
  };

  toLua =
    value:
    if builtins.isString value then
      builtins.toJSON value
    else if builtins.isBool value then
      (if value then "true" else "false")
    else if builtins.isInt value || builtins.isFloat value then
      toString value
    else if builtins.isList value then
      "{ " + lib.concatStringsSep ", " (map toLua value) + " }"
    else if builtins.isAttrs value then
      "{\n"
      + lib.concatStringsSep "\n" (
        lib.mapAttrsToList (name: item: "  [${builtins.toJSON name}] = ${toLua item},") value
      )
      + "\n}"
    else
      throw "Unsupported value in Phoenix Caelestia Lua variables";

  renderLuaTable = attrs: toLua attrs;

  hyprUser = ''
    hl.config({ input = {
      kb_variant = ${builtins.toJSON nixosConfig.services.xserver.xkb.variant},
      kb_options = ${builtins.toJSON nixosConfig.services.xserver.xkb.options},
    } })
    -- Audio left the Kando Global menu for Focus blank (2026-12-19).
    hl.bind("SUPER + A", hl.dsp.exec_cmd("${pkgs.pwvucontrol}/bin/pwvucontrol"))
    hl.layer_rule({
      name = "phoenix-blank",
      match = { namespace = "^phoenix-blank(-focus)?$" },
      no_anim = true,
      order = -1000,
    })
    ${builtins.readFile ./idle/blank-cursor.lua}
    ${phoenixGameWindowsHyprLua}
    ${phoenixKandoHyprLua}
    ${phoenixAgentGuiHyprLua}
    ${phoenixWorkspacesHyprLua}

    hl.monitor({
      output = "DP-1",
      mode = "3840x2160@144",
      position = "0x0",
      scale = ${toString desktopScale},
    })

    hl.monitor({
      output = "${centerMonitor.output}",
      mode = "${centerMonitor.mode}",
      position = "2400x0",
      scale = ${toString desktopScale},
    })

    hl.monitor({
      output = "DP-2",
      mode = "3840x2160@144.05",
      position = "4800x0",
      scale = ${toString desktopScale},
    })

    -- Phoenix-specific SDDM + NVIDIA adaptation for Caelestia issue #1754
    -- (https://github.com/caelestia-dots/shell/issues/1754):
    -- Session.Terminate() tears down start-hyprland with the session scope. Use
    -- Hyprland's graceful shutdown utility and return to SDDM's actual greeter VT1.
    -- Remove if Phoenix changes display manager or upstream logout behavior is fixed.
    hl.config({
      misc = {
        vrr = 2,
      },
      -- Kando disables its own pointer moves; compositor focus activation can
      -- still warp it. The pinned compositor exposes only a global guard.
      cursor = {
        no_warps = true,
      },
      xwayland = {
        force_zero_scaling = true,
      },
    })
  '';

  caelestiaFirefoxChrome = builtins.readFile (dots + "/firefox/userChrome.css");
  phoenixFirefoxChrome = "";
  upstreamStarship = builtins.fromTOML (builtins.readFile (dots + "/starship.toml"));
  gtkTheme = {
    name = "adw-gtk3-dark";
    package = pkgs.adw-gtk3;
  };
in
{
  imports = [
    inputs.caelestia-shell.homeManagerModules.default
    ./hypr-persist/default.nix
    ./refresh-guard
    ./integrations/firefox-window-identity
    ./kando
    ./workspaces
    ./hyprland/gaming/windows
    ./thunar/default.nix
    ./timewall/default.nix
  ];

  phoenix.kando.enable = true;
  phoenix.refreshGuard = centerMonitor;
  phoenix.workspaces.monitors = {
    "DP-1".first = 1;
    "HDMI-A-2".first = 6;
    "DP-2".first = 11;
  };
  _module.args.phoenixBlankCommand = "${blank}/bin/blank";

  # Mirror only Home Manager Hyprland's generic session lifecycle: import the
  # compositor environment, then activate the target linked to the graphical
  # session. Caelestia itself remains independently dot-started below.
  systemd.user.targets.hyprland-session.Unit = {
    Description = "Hyprland compositor session";
    Documentation = [ "man:systemd.special(7)" ];
    BindsTo = [ "graphical-session.target" ];
    Wants = [ "graphical-session-pre.target" ];
    After = [ "graphical-session-pre.target" ];
  };

  programs.caelestia = {
    enable = true;
    package = caelestiaShell;
    # Package changes must replace the running shell: IPC selects its store path.
    systemd = {
      enable = true;
      target = "hyprland-session.target";
    };
    cli = {
      enable = true;
      package = caelestiaCli;
    };
  };

  # Adopt a matching unmanaged instance during migration to service ownership.
  # The package wrapper scopes kill to this config path, not other Quickshell apps.
  systemd.user.services.caelestia.Service.ExecStartPre = [
    "-${caelestiaShell}/bin/caelestia-shell kill"
  ];

  # Keep one Nix-owned baseline while leaving shell.json as a normal writable
  # file so Caelestia's Settings UI and file watcher can operate on it.
  xdg.dataFile."caelestia/shell.json.nix-baseline".source = caelestiaShellBaseline;

  # Boot initializes missing files but keeps experiments. Direct HM activation
  # and NixOS switch/test reassert the complete baseline with the same writer.
  home.activation.caelestiaShellSettings =
    lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]
      ''
        mode=reassert
        if [ "''${PHOENIX_PRESERVE_MUTABLE_BASELINES:-0}" = 1 ]; then
          mode=preserve
        fi
        run ${caelestiaSettingsWriter} "$mode" ${caelestiaShellBaseline} ${lib.escapeShellArg "${config.xdg.configHome}/caelestia/shell.json"} object
      '';

  # Deploy upstream dotfiles as static, store-backed files. Home Manager's
  # recursive linking leaves the directories themselves writable, including
  # hypr/scheme for the runtime-generated current.lua.
  xdg.configFile = {
    # Disabling the entry prevents both launch-on-special and move-on-toggle.
    # move=false alone would still launch a missing Discord into the overlay.
    "caelestia/cli.json".text = builtins.toJSON {
      toggles.communication.discord.enable = false;
    };

    "hypr" = {
      source = "${caelestiaDots}/hypr";
      recursive = true;
    };

    "caelestia/hypr-vars.lua".text = "return ${renderLuaTable hyprVars}\n";
    "caelestia/hypr-user.lua".text = hyprUser;
    "caelestia/user-config.fish".text = "# Phoenix Fish extension point; managed by Home Manager.\n";

    # Set an explicit save path so Swappy does not fall back to XDG Desktop.
    # Swappy 1.8.0 supports PNG output only.
    "swappy/config".text = ''
      [Default]
      save_dir=${config.home.homeDirectory}/Pictures/Screenshots
      save_filename_format=swappy-%Y%m%d_%H%M%S.png
    '';

    "fish" = {
      source = dots + "/fish";
      recursive = true;
    };
    "foot/foot.ini".source = dots + "/foot/foot.ini";
    "fastfetch" = {
      source = dots + "/fastfetch";
      recursive = true;
    };
    "btop/btop.conf".source = dots + "/btop/btop.conf";
    "micro/settings.json".source = dots + "/micro/settings.json";
  };

  # Caelestia's launcher matches names only, not keywords. Override the packaged
  # entry under its own ID so "sound", "audio" and "pipewire" all find the mixer.
  xdg.desktopEntries."com.saivert.pwvucontrol" = {
    name = "Sound & Audio (PipeWire)";
    genericName = "Volume Control";
    exec = "pwvucontrol";
    icon = "com.saivert.pwvucontrol";
    categories = [
      "Audio"
      "System"
    ];
    settings.Keywords = "PipeWire;Volume;Audio;Mixer;Control;Sound;";
  };

  xdg.userDirs = {
    enable = true;
    setSessionVariables = true;
  };

  programs.starship = {
    enable = true;
    settings = upstreamStarship;
  };

  home.packages = with pkgs; [
    bat
    bluez
    btop
    blank
    cliphist
    coreutils
    curl
    direnv
    eza
    fastfetch
    fish
    foot
    gammastep
    glib
    gnome-keyring
    hyprpicker
    jq
    lazygit
    libnotify
    micro
    procps
    pwvucontrol
    ripgrep
    systemd
    trash-cli
    papirus-folders
    xdg-user-dirs
    wl-clipboard
    zoxide
  ];

  # Upstream defaults for GTK/Qt theme components, expressed declaratively.
  gtk = {
    enable = true;
    theme = gtkTheme;
    gtk4.theme = gtkTheme;
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "kde";
    style = {
      name = "Darkly";
      package = pkgs.darkly;
    };
  };

  home.pointerCursor = {
    enable = true;
    name = "Sweet-cursors";
    package = pkgs.sweet-nova;
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  # Caelestia supplies the CSS baseline; append any Phoenix chrome CSS after it.
  # Firefox privacy, policy, extensions, and profile settings remain in the
  # existing Phoenix Firefox module and merge with these profile additions.
  programs.firefox.profiles = lib.genAttrs [ "hardened" "compat" "clean" ] (_: {
    userChrome = caelestiaFirefoxChrome + "\n" + phoenixFirefoxChrome;
    settings."toolkit.legacyUserProfileCustomizations.stylesheets" = true;
  });
}
