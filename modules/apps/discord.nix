{ pkgs, user, ... }:

{
  nixpkgs.config.allowUnfreePackages = [ "discord" "discord-unwrapped" ];

  home-manager.users.${user.name}.home.packages = [ pkgs.discord ];
}
