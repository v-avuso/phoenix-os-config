{ pkgs, user, ... }:
{
  imports = import ../../discover.nix "default.nix" ./.;
  home-manager.users.${user.name}.imports = import ../../discover.nix "home.nix" ./.;

  nixpkgs.config.allowUnfreePackages = [
    "steam"
    "steam-unwrapped"
  ];
  programs.steam.enable = true;
  environment.systemPackages = [ pkgs.lutris-free ];
}
