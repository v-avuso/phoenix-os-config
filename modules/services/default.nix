{ user, ... }:
{
  imports = import ../discover.nix "default.nix" ./.;
  home-manager.users.${user.name}.imports = import ../discover.nix "home.nix" ./.;
}
