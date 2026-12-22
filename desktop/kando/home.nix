{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.phoenix.kando;
  desktop = import ./hyprland { inherit config pkgs; };
  # Exact 2.3 schemas: top-level settings; --config-dir is silently ignored.
  settings = {
    version = "2.3.0";
    showIntroductionDialog = false;
    enableVersionCheck = false;
    enableDarkModeForMenuThemes = true;
    enableMarkingMode = true;
    enableTurboMode = true;
    # Select at the default 100px item radius (50px stroke + 50px dead zone).
    fixedStrokeLength = 50;
    hoverModeNeedsConfirmation = false;
    keepInputFocus = false;
    warpMouse = false;
    enableAchievements = false;
    enableAchievementNotifications = false;
  };
  item = name: icon: angle: type: data: {
    inherit
      name
      icon
      angle
      type
      data
      ;
    iconTheme = "material-symbols-rounded";
  };
  command =
    name: icon: angle: text:
    item name icon angle "command" {
      # Kando's private XDG config must not become a launched app's profile.
      # Upstream isolation uses a separate user unit so restarting Kando also
      # does not kill applications launched through its menu.
      command = "${pkgs.coreutils}/bin/env XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} ${text}";
      detached = true;
      isolated = true;
      delayed = true;
    };
  # Entries for commands that this desktop does not offer are left out.
  optional = value: entry: if value == null then null else entry value;
  hotkey =
    name: icon: angle: key:
    item name icon angle "hotkey" {
      hotkey = key;
      delayed = true;
      inhibitShortcuts = false;
    };
  copyAt = angle: hotkey "Copy" "content_copy" angle "ControlLeft+KeyC";
  copy = copyAt 0;
  fullscreen = hotkey "Fullscreen" "fullscreen" 0 "F11";
  sidebar = hotkey "Toggle sidebar" "side_navigation" 315 "ControlLeft+ShiftLeft+KeyS";
  paste = hotkey "Paste" "content_paste" 180 "ControlLeft+KeyV";
  menu =
    name: id: conditions: children:
    {
      shortcutID = id;
      shortcut = "";
      centered = false;
      anchored = false;
      # Hover gestures execute final actions while the side button is held.
      hoverMode = true;
      root = {
        inherit name;
        children = builtins.filter (entry: entry != null) children;
        type = "submenu";
        icon = "apps";
        iconTheme = "material-symbols-rounded";
      };
    }
    // lib.optionalAttrs (conditions != null) { inherit conditions; };
  menus = {
    version = "2.3.0";
    collections = [ ];
    menus = [
      (menu "Global" "global-menu" null [
        (optional cfg.overviewCommand (command "Overview" "view_quilt" 0))
        (command "Terminal" "terminal" 45 "${pkgs.foot}/bin/foot")
        (optional cfg.nextCommand (command "Next workspace" "arrow_forward" 90))
        (optional cfg.blankCommand (command "Blank screen" "bedtime" 135))
        (command "Close window" "close" 180 desktop.commands.closeWindow)
        (optional cfg.blankCommand (blank: command "Focus blank" "contrast" 225 "${blank} focus"))
        (optional cfg.previousCommand (command "Previous workspace" "arrow_back" 270))
        (command "Files" "folder" 315 "${pkgs.xdg-utils}/bin/xdg-open \"${config.home.homeDirectory}\"")
      ])
      (menu "Context" "contextual-menu" null [
        copy
        paste
      ])
      (menu "Firefox" "contextual-menu" { appName = "/^(firefox|firefox-devedition)$/i"; } [
        fullscreen
        (hotkey "New tab" "add" 45 "ControlLeft+KeyT")
        (hotkey "Forward" "arrow_forward" 90 "AltLeft+ArrowRight")
        (copyAt 135)
        paste
        (hotkey "Reload" "refresh" 225 "ControlLeft+KeyR")
        (hotkey "Back" "arrow_back" 270 "AltLeft+ArrowLeft")
        sidebar
      ])
      (menu "ChatGPT" "contextual-menu" { appName = "/^codex-desktop(-sandboxed)?$/"; } [
        fullscreen
        (copyAt 45)
        (hotkey "Select all" "select_all" 90 "ControlLeft+KeyA")
        paste
        sidebar
      ])
    ];
  };
  configBaseline = pkgs.writeText "kando-config-baseline.json" (builtins.toJSON settings);
  menusBaseline = pkgs.writeText "kando-menus-baseline.json" (builtins.toJSON menus);
  # Stock 2.3 discards GlobalShortcuts.Deactivated. The desktop adapter supplies
  # both edges; this narrow patch feeds that lifetime into Kando's existing
  # PointerInput. Unlike uinput/click adapters, no synthetic input escapes the
  # menu or requires another privileged device owner. Remove when upstream
  # supports portal hold/release; re-review at the version assertion below.
  heldKando = pkgs.kando.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./patches/shortcut-hold.patch
      ./patches/portal-app-id.patch
    ];
  });
  wrapped = pkgs.symlinkJoin {
    name = "kando-phoenix-${pkgs.kando.version}";
    paths = [ heldKando ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      rm "$out/bin/kando"
      makeWrapper ${heldKando}/bin/kando "$out/bin/kando" \
        --set XDG_CONFIG_HOME ${lib.escapeShellArg "${config.xdg.configHome}/phoenix-kando"} \
        --set KANDO_HOLD_SHORTCUT_IDS global-menu,contextual-menu \
        --prefix PATH : ${lib.makeBinPath [ pkgs.systemd ]} \
        --add-flags --ozone-platform=wayland
      rm "$out/share/applications/kando.desktop"
      # The portal resolves Kando's app ID against the desktop entry basename.
      desktopEntry="$out/share/applications/menu.kando.Kando.desktop"
      install -m644 ${heldKando}/share/applications/kando.desktop "$desktopEntry"
      substituteInPlace "$desktopEntry" \
        --replace-fail 'Exec=kando %U' "Exec=$out/bin/kando %U"
    '';
  };
  menuCommand =
    action:
    lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Command that ${action}. Null removes the menu entry.";
    };
in
{
  options.phoenix.kando.enable = lib.mkEnableOption "contextual Kando menus";
  options.phoenix.kando.hyprland = lib.mkOption {
    type = lib.types.package;
    default = pkgs.hyprland;
    defaultText = lib.literalExpression "pkgs.hyprland";
    description = "Package of the running Hyprland, for its hyprctl.";
  };
  options.phoenix.kando.lua = lib.mkOption {
    type = lib.types.lines;
    readOnly = true;
    description = "Hyprland configuration of this module.";
  };
  options.phoenix.kando.isGameWindow = lib.mkOption {
    type = lib.types.str;
    default = "function() return false end";
    description = "Lua expression for a function that recognizes game windows.";
  };
  options.phoenix.kando.blankCommand = menuCommand "blanks the screens; `focus` keeps the middle one";
  options.phoenix.kando.overviewCommand = menuCommand "shows the workspace overview";
  options.phoenix.kando.nextCommand = menuCommand "switches to the next workspace";
  options.phoenix.kando.previousCommand = menuCommand "switches to the previous workspace";
  options.phoenix.kando.gameBypass = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Route held side-button shortcuts to classified games instead of Kando.";
  };
  options.phoenix.kando.gameButtons = lib.mkOption {
    type = lib.types.enum [ "mouse" "keys" ];
    default = "mouse";
    description = "Translate game shortcuts to native mouse buttons, or retain F23/F24 key passthrough.";
  };
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.kando.version == "2.3.0";
        message = "Review Kando schemas and adapter before upgrading Phoenix's pinned 2.3 integration.";
      }
    ];
    phoenix.kando.lua = desktop.lua;
    home.packages = [ wrapped ];
    phoenix.mutableSettings.files = {
      "kando/config.json" = {
        source = configBaseline;
        target = "phoenix-kando/kando/config.json";
      };
      "kando/menus.json" = {
        source = menusBaseline;
        target = "phoenix-kando/kando/menus.json";
      };
    };
    systemd.user.services.kando-shortcut-recovery = desktop.shortcutRecoveryService;
    # Requested restart semantics: only these two declarations reset at every
    # start, including login. Promote GUI experiments before restarting Kando.
    # Chromium caches, achievements and other app state are never reconciled.
    systemd.user.services.kando = {
      Unit = {
        Description = "Phoenix contextual radial menus";
        X-Restart-Triggers = [
          configBaseline
          menusBaseline
        ];
        PartOf = [ desktop.sessionTarget ];
        After = [ desktop.sessionTarget ];
      };
      Service = {
        ExecStartPre = [
          config.phoenix.mutableSettings.files."kando/config.json".reassert
          config.phoenix.mutableSettings.files."kando/menus.json".reassert
        ];
        # A recognized no-op startup action suppresses 2.3's default editor window.
        ExecStart = "${wrapped}/bin/kando --close-menu";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ desktop.sessionTarget ];
    };
  };
}
