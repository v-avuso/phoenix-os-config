# The app from Anthropic's package and the packaging in `packaging`, outside the system build.
{
  packaging,
  nixpkgs, # locked flake input as JSON
}:
let
  pkgs = import (builtins.fetchTree (builtins.fromJSON nixpkgs)) {
    config.allowUnfreePredicate = package: package.pname == "claude-desktop";
  };
in
pkgs.callPackage (/. + "${packaging}/package.nix") { withGnomeSearchProvider = false; }
