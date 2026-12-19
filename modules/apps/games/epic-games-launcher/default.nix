# Epic's official Linux launcher (preview). Installed regardless of the
# optional Easy Anti-Cheat boot, so installed games stay usable.
{ pkgs, ... }:
{
  nixpkgs.config.allowUnfreePackages = [ "epic-games-launcher" ];
  environment.systemPackages = [ (pkgs.callPackage ./package.nix { }) ];
}
