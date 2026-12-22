{
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
let
  # Discord 1.0.171 loads modules only from build_info.json's localModulesRoot.
  # nixos-26.11 lacks NixOS/nixpkgs#596428 (merged 2026-12-02), so startup fails
  # with "Cannot find module 'discord_desktop_core'". Return to `pkgs.discord`
  # once the stable discord package sets localModulesRoot.
  discord =
    (import inputs.nixpkgs-unstable {
      system = pkgs.stdenv.hostPlatform.system;
      config.allowUnfreePredicate =
        package:
        builtins.elem (lib.getName package) [
          "discord"
          "discord-unwrapped"
        ];
    }).discord;
in
{
  home-manager.users.${user.name}.home.packages = [ discord ];
}
