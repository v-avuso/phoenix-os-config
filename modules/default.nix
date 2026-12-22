{ user, ... }:
{
  imports = import ./discover.nix "default.nix" ./.;
  home-manager.users.${user.name}.imports =
    [ ../commands/home.nix ] ++ import ./discover.nix "home.nix" ./.;
}
