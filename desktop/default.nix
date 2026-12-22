# Phoenix's Hyprland desktop.
{ user, ... }:
{
  imports = import ../modules/discover.nix "default.nix" ./.;
  home-manager.users.${user.name}.imports = import ../modules/discover.nix "home.nix" ./.;
}
