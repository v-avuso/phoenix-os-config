# Phoenix's Hyprland desktop. The folders here know nothing about each other;
# this file is the only place that connects them.
{
  config,
  inputs,
  lib,
  user,
  ...
}:
let
  inherit (config.phoenix.host) monitors;
  primary = lib.findFirst (monitor: monitor.primary) null monitors;
  hyprlandPackages = config.phoenix.hyprland.packages;
in
{
  imports = import ../modules/discover.nix "default.nix" ./.;

  # Hue sync needs app identities in screen-sharing requests.
  programs.hyprland.portalPackage = import ./hue-lighting/portal.nix {
    portal = hyprlandPackages.xdg-desktop-portal-hyprland;
  };

  phoenix.claudeDesktop = {
    browser = config.home-manager.users.${user.name}.programs.firefox.finalPackage;
    updateAfter = "phoenix-updates.service";
  };

  phoenix.sourcegit.screenScales = map (monitor: { inherit (monitor) output scale; }) (
    lib.filter (monitor: monitor.primary) monitors ++ lib.filter (monitor: !monitor.primary) monitors
  );

  home-manager.users.${user.name} =
    {
      config,
      osConfig,
      ...
    }:
    let
      cfg = config.phoenix;
    in
    {
      imports = import ../modules/discover.nix "home.nix" ./.;

      phoenix = {
        caelestia = {
          inherit monitors;
          hyprland = hyprlandPackages.hyprland;
          keyboard = { inherit (osConfig.services.xserver.xkb) variant options; };
          # hypr-persist saves the session while the compositor still runs.
          stopBeforeExit = [ "hypr-persist.service" ];
          # Prefer the contained entry without renaming it or favouriting Native.
          # Query ordering still depends on Caelestia's fuzzy match/frequency score.
          settings.launcher.favouriteApps = [ "codex-desktop-sandboxed" ];
          # The list replaces upstream's, so it repeats those five.
          settings.bar.workspaces.specialWorkspaceIcons =
            lib.mapAttrsToList (name: icon: { inherit name icon; }) {
              special = "star";
              communication = "forum";
              music = "music_cast";
              todo = "checklist";
              sysmon = "monitor_heart";
            }
            ++ lib.mapAttrsToList (name: app: {
              inherit name;
              inherit (app) icon;
            }) cfg.quickView.apps;
          # The order matters: Kando uses the predicate that game windows defines.
          extraLua = lib.concatStringsSep "\n" [
            cfg.gameWindows.lua
            cfg.kando.lua
            osConfig.phoenix.agent.gui.hyprlandLua
            cfg.workspaces.lua
            cfg.quickView.lua
            # Last: it wins over the rules that place single apps.
            cfg.agentWindows.lua
          ];
        };

        # Claude keeps its place on a normal workspace and the shortcut borrows it.
        # Obsidian lives in the view until the launcher brings it to a workspace.
        quickView = {
          hyprland = hyprlandPackages.hyprland;
          apps = {
            claude = {
              key = "SUPER + C";
              class = "com.anthropic.Claude";
              command = "claude-desktop";
              icon = "smart_toy";
            };
            obsidian = {
              key = "SUPER + O";
              class = "md.obsidian.Obsidian";
              command = "obsidian";
              icon = "book_2";
              # The vault in "Note - Vault - Obsidian 1.2.3".
              instance = "^.* %- (.+) %- Obsidian [%d.]+$";
              desktopEntry = {
                id = "md.obsidian.Obsidian";
                name = "Obsidian";
                comment = "Knowledge base";
                icon = "obsidian";
                categories = [ "Office" ];
                mimeType = [ "x-scheme-handler/obsidian" ];
                settings.StartupWMClass = "md.obsidian.Obsidian";
              };
            };
          };
        };

        gameWindows = {
          # Native Wine Wayland windows lack Caelestia's steam_app_default game tag.
          extraClasses = lib.mkIf osConfig.phoenix.wow.enable [ "wow.exe" ];
          # WoW must never follow the mouse to another monitor.
          wowMonitor = lib.mkIf (primary != null) primary.output;
        };

        kando = {
          enable = lib.mkDefault true;
          hyprland = hyprlandPackages.hyprland;
          blankCommand = "${cfg.caelestia.blank}/bin/blank";
          isGameWindow = cfg.gameWindows.predicate;
          inherit (cfg.workspaces) overviewCommand nextCommand previousCommand;
        };

        workspaces = {
          inherit hyprlandPackages;
          monitors = lib.listToAttrs (
            map (monitor: lib.nameValuePair monitor.output { first = monitor.firstWorkspace; }) monitors
          );
        };

        refreshGuard = lib.mkIf (primary != null) { inherit (primary) output mode; };

        timewall = {
          package = inputs.timewall.packages.${hyprlandPackages.stdenv.hostPlatform.system}.default;
          caelestia = "${config.programs.caelestia.cli.package}/bin/caelestia";
        };

        hueLighting.portalPackage = osConfig.programs.hyprland.portalPackage;

        hyprPersist = {
          source = inputs.hypr-persist;
          # Each vault returns to its own place, on a workspace or in the view.
          identity."md.obsidian.Obsidian" = "^.* - (.+) - Obsidian [\\d.]+$";
          # Both main apps remain restorable. Exact supported overrides prevent the
          # /proc fallback from launching a sandbox's bare Electron executable.
          # Current-system paths keep remembered commands valid across deployments.
          launchCommands = {
            codex-desktop = "/run/current-system/sw/bin/codex-desktop";
            codex-desktop-sandboxed = "/run/current-system/sw/bin/codex-desktop-sandboxed";
            # Their launcher entries open an overlay instead of starting the app.
            discord = "Discord";
            psysonic = "psysonic";
            "md.obsidian.Obsidian" = "obsidian";
          };
        };
      };

      # Firefox follows Caelestia's colours in every profile.
      programs.firefox.profiles = lib.genAttrs [ "hardened" "compat" "clean" ] (_: {
        userChrome = cfg.caelestia.firefoxChrome + "\n";
        settings."toolkit.legacyUserProfileCustomizations.stylesheets" = true;
      });
    };
}
