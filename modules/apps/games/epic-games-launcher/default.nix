# Epic's official Linux launcher (preview). Not imported by default; a host
# that can boot an Easy Anti-Cheat system imports it (hosts/metal/ssd4tb/eac.nix).
{ pkgs, ... }:
{
  nixpkgs.config.allowUnfreePackages = [ "epic-games-launcher" ];
  environment.systemPackages = [ (pkgs.callPackage ./package.nix { }) ];
}
