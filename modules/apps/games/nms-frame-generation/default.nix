{ pkgs, ... }:
{
  # The explicit layer is inert unless a game requests it. No Man's Sky's
  # per-game launch options are documented in README.md.
  environment.systemPackages = [ (import ./package.nix { inherit pkgs; }) ];
}
