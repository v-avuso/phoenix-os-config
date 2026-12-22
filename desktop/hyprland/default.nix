{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
let
  hyprlandPackages = config.phoenix.hyprland.packages;
  filterHyprlandSession =
    package:
    (pkgs.symlinkJoin {
      name = "hyprland-phoenix";
      paths = [ package ];
      postBuild = ''
        rm -f "$out/share/wayland-sessions/hyprland-uwsm.desktop"
      '';
    })
    // {
      inherit (package) version;
      meta = package.meta // {
        outputsToInstall = [ "out" ];
      };
      providedSessions = builtins.filter (session: session != "hyprland-uwsm") package.providedSessions;
      override =
        {
          enableXWayland ? true,
        }:
        filterHyprlandSession (package.override { inherit enableXWayland; });
    };
  hyprlandPhoenix = filterHyprlandSession hyprlandPackages.hyprland;
in
{
  options.phoenix.hyprland.packages = lib.mkOption {
    type = lib.types.pkgs;
    default = (import ./packages.nix { inherit inputs pkgs; }).hyprland;
    defaultText = "Hyprland's package set, held back while updates.json says so";
    description = "Package set for the compositor and everything that must match its interface.";
  };

  config = {
    programs.hyprland = {
      enable = true;
      # Upstream ships both desktop entries. Phoenix deliberately does not use
      # UWSM yet, so filter only its unsupported login choice. Remove this when
      # Phoenix adopts UWSM.
      package = hyprlandPhoenix;
      portalPackage = lib.mkDefault hyprlandPackages.xdg-desktop-portal-hyprland;
      xwayland.enable = true;
      withUWSM = false;
    };
    services.displayManager.defaultSession = "hyprland";

    xdg.portal = {
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.common.default = [
        "hyprland"
        "gtk"
      ];
    };

    programs.dconf.enable = true;
    programs.ydotool.enable = true;
    services.geoclue2.enable = true;

    users.users.${user.name}.extraGroups = [ "ydotool" ];

    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];

    # hyprshutdown --vt 1 needs a privileged VT return for NVIDIA + SDDM; keep
    # authorization to this user's chvt 1 command only. Remove if display-manager
    # or upstream logout behavior makes the VT handoff unnecessary.
    security.sudo-rs.extraRules = [
      {
        users = [ user.name ];
        runAs = "root";
        commands = [
          {
            command = "${pkgs.util-linux}/bin/chvt 1";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];
  };
}
