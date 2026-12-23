{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.phoenix.caelestia;
  dots = inputs.caelestia-dots;
  system = pkgs.stdenv.hostPlatform.system;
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
          patch -p1 < ${./patches/caelestia-gtk-thunar.patch}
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
          patches = [ ./patches/quickshell-hyprland-stale-workspace.patch ];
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
          ./patches/caelestia-u2f-lock.patch
          ./patches/caelestia-idle-command.patch
          ./patches/caelestia-audio-popout.patch
          ./patches/caelestia-hidden-bar.patch
        ];
        postPatch = (old.postPatch or "") + ''
          cp ${./idle/BlankScreen.qml} modules/BlankScreen.qml
          substituteInPlace assets/pam.d/u2f \
            --replace-fail '@PAM_U2F_SO@' '${pkgs.pam_u2f}/lib/security/pam_u2f.so'
        '';
      });

  # Caelestia's own logout ends the session scope and with it the compositor, before
  # applications can close: https://github.com/caelestia-dots/shell/issues/1754
  # Stop while the compositor still has clients: upstream SIGTERM saves their
  # final state before graceful shutdown starts closing applications.
  logout = pkgs.writeShellScript "phoenix-hyprland-logout" ''
    ${lib.concatMapStringsSep "\n" (unit: "${pkgs.systemd}/bin/systemctl --user stop ${unit} || exit $?") cfg.stopBeforeExit}
    exec ${pkgs.hyprshutdown}/bin/hyprshutdown --vt 1
  '';
  # Hyprland runs it, so closing the terminal or panel that asked does not stop it.
  logoutCommand = [
    "${cfg.hyprland}/bin/hyprctl"
    "dispatch"
    "hl.dsp.exec_cmd('${logout}')"
  ];
  # Reboot and power-off otherwise race the compositor: the final save then
  # cannot query Hyprland and keeps up to one save interval of stale state.
  # Never block the power action on a failed save.
  savedPowerAction =
    action:
    pkgs.writeShellScript "phoenix-${action}" ''
      ${lib.concatMapStringsSep "\n" (unit: "${pkgs.systemd}/bin/systemctl --user stop ${unit} || true") cfg.stopBeforeExit}
      exec ${pkgs.systemd}/bin/systemctl ${action}
    '';

  caelestiaSettings = {
    # Three percentage points per scroll step; keep equal to volumeStep below.
    services.audioIncrement = 0.03;
    # The bar takes no space: it shows with the launcher and, with showOnHover,
    # while the pointer is at its edge. That stripe blocks clicks on the window below.
    bar.persistent = false;
    bar.showOnHover = true;
    # No frame around the screen; the panels still come out of its edges.
    border.thickness = 0;
    border.rounding = 0;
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

    session.commands.logout = logoutCommand;
    session.commands.reboot = [ "${savedPowerAction "reboot"}" ];
    session.commands.shutdown = [ "${savedPowerAction "poweroff"}" ];
  };

  caelestiaShellBaseline = pkgs.writeText "caelestia-shell-baseline.json" (
    builtins.toJSON (lib.recursiveUpdate caelestiaSettings cfg.settings) + "\n"
  );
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
      # Upstream's rule opens the overlay for every Discord window; ours is silent.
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
    # A lone window fills the screen; upstream gives it the widest gap.
    singleWindowGapsOut = 0;
    # Super+C shows Claude; see the desktop wiring.
    kbEditor = "SUPER + ALT + C";
    # Nixpkgs' Sweet cursor theme is case-sensitive; upstream's lowercase
    # default otherwise fails to identify the installed theme.
    cursorTheme = "Sweet-cursors";
  };

  # Launcher entries of apps that live on an overlay. Links go to the app itself.
  overlayLauncher =
    overlay: linkCommand:
    pkgs.writeShellScript "phoenix-overlay-${overlay}" ''
      hyprctl() { ${cfg.hyprland}/bin/hyprctl eval "$1"; }
      if [ "$#" -gt 0 ]; then
        hyprctl 'hl.dispatch(hl.dsp.focus({ workspace = "special:${overlay}" }))'
        exec ${linkCommand} "$@"
      fi
      hyprctl 'phoenix_show_overlay("${overlay}")'
    '';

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
      kb_variant = ${builtins.toJSON cfg.keyboard.variant},
      kb_options = ${builtins.toJSON cfg.keyboard.options},
    } })
    -- Audio left the Kando Global menu for Focus blank (2026-12-19).
    hl.bind("SUPER + A", hl.dsp.exec_cmd("${pkgs.pwvucontrol}/bin/pwvucontrol"))
    -- A border takes space, so an inactive lone window would show the wallpaper around it.
    -- The glow marks the active window inside its own edge instead.
    hl.config({ decoration = { glow = {
      enabled = true, range = 3, render_power = 1,
      color = require("variables").activeWindowBorderColour,
      color_inactive = "rgba(00000000)",
    } } })
    -- Round corners of a window that fills the screen would show the wallpaper too.
    -- Upstream removes the gap only on normal workspaces; an overlay fills the screen too.
    hl.workspace_rule({ workspace = "w[tv1]s[true]", gaps_out = 0 })
    for _, alone in ipairs({ "w[tv1]s[false]", "f[1]s[false]", "w[tv1]s[true]" }) do
      hl.window_rule({ match = { float = false, workspace = alone }, rounding = 0, border_size = 0 })
    end
    -- Silent: Discord replaces its window while starting and updating, and each one
    -- would open the overlay. Super+D and Super+M open it before starting the app.
    hl.window_rule({ match = { class = "^discord$" }, workspace = "special:communication silent" })
    hl.window_rule({ match = { class = "^psysonic$" }, workspace = "special:music silent" })
    -- Like their shortcuts, but never closes an overlay that is already open.
    function phoenix_show_overlay(name)
      local active = hl.get_active_special_workspace()
      if not (active and active.name == "special:" .. name) then
        require("utils.functions").toggle(name)()
      end
    end
    hl.layer_rule({
      name = "phoenix-blank",
      match = { namespace = "^phoenix-blank(-focus)?$" },
      no_anim = true,
      order = -1000,
    })
    ${builtins.readFile ./idle/blank-cursor.lua}
    ${cfg.extraLua}

    ${lib.concatMapStringsSep "\n" (monitor: ''
      hl.monitor({
        output = "${monitor.output}",
        mode = "${monitor.mode}",
        position = "${monitor.position}",
        scale = ${toString monitor.scale},
      })
    '') cfg.monitors}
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

  upstreamStarship = builtins.fromTOML (builtins.readFile (dots + "/starship.toml"));
  gtkTheme = {
    name = "adw-gtk3-dark";
    package = pkgs.adw-gtk3;
  };
in
{
  imports = [
    inputs.caelestia-shell.homeManagerModules.default
  ];

  options.phoenix.caelestia = {
    monitors = lib.mkOption {
      type = lib.types.listOf lib.types.attrs;
      default = [ ];
      description = "Monitors with output, mode, position and scale; the rest follow Caelestia's defaults.";
    };
    keyboard = {
      variant = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "XKB layout variant.";
      };
      options = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "XKB options.";
      };
    };
    hyprland = lib.mkOption {
      type = lib.types.package;
      default = pkgs.hyprland;
      defaultText = lib.literalExpression "pkgs.hyprland";
      description = "Package of the running Hyprland, for its hyprctl.";
    };
    settings = lib.mkOption {
      inherit (pkgs.formats.json { }) type;
      default = { };
      description = "Shell settings added to those of this module.";
    };
    extraLua = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Hyprland configuration of other modules.";
    };
    stopBeforeExit = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "User services to stop before logout, reboot and shutdown end the compositor.";
    };
    blank = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "Command that blanks the screens.";
    };
    firefoxChrome = lib.mkOption {
      type = lib.types.lines;
      readOnly = true;
      description = "Firefox style that follows the desktop colours.";
    };
  };

  config = {
    phoenix.caelestia = {
      inherit blank;
      firefoxChrome = builtins.readFile (dots + "/firefox/userChrome.css");
    };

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

    # The Settings UI and file watcher need a writable shell.json.
    phoenix.mutableSettings.files."caelestia/shell.json".source = caelestiaShellBaseline;

    # Deploy upstream dotfiles as static, store-backed files. Home Manager's
    # recursive linking leaves the directories themselves writable, including
    # hypr/scheme for the runtime-generated current.lua.
    xdg.configFile = {
      # Super+M starts or fetches Psysonic; upstream's Spotify is not installed.
      "caelestia/cli.json".text = builtins.toJSON {
        toggles.music = {
          spotify.enable = false;
          psysonic = {
            enable = true;
            match = [ { class = "psysonic"; } ];
            command = [ "psysonic" ];
            move = true;
          };
        };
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

    # Discord and Psysonic never get a window on a workspace: their entries open the
    # overlay as Super+D and Super+M do.
    xdg.desktopEntries.discord = {
      name = "Discord";
      genericName = "Instant Messenger";
      comment = "All-in-one cross-platform voice and text chat for gamers";
      exec = "${overlayLauncher "communication" "Discord --url --"} %u";
      icon = "discord";
      categories = [
        "Network"
        "InstantMessaging"
      ];
      mimeType = [ "x-scheme-handler/discord" ];
      settings.StartupWMClass = "discord";
    };
    xdg.desktopEntries.psysonic = {
      name = "Psysonic";
      comment = "Subsonic-compatible music player";
      exec = "${overlayLauncher "music" "psysonic"}";
      icon = "psysonic";
      categories = [
        "AudioVideo"
        "Audio"
        "Player"
      ];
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
      (writeShellScriptBin "phoenix-logout" "exec ${lib.escapeShellArgs logoutCommand}")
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
  };
}
