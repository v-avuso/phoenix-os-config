# Keep the compositor/plugin ABI and recovery kernel on accepted package sets.
# Ordinary application sources continue advancing through the normal updater.
{ inputs, pkgs, policy ? builtins.fromJSON (builtins.readFile ../../config/updates.json) }:
let
  system = pkgs.stdenv.hostPlatform.system;
  held = name: fallback:
    if !(policy.holds ? ${name}) then fallback else
    import (builtins.getFlake "github:NixOS/nixpkgs/${policy.holds.${name}.pin}") {
      inherit system;
      config = builtins.removeAttrs (pkgs.config or { }) [ "rewriteURL" ];
    };
  hyprland = held "hyprland" inputs.nixpkgs-unstable.legacyPackages.${system};
in {
  hyprland = hyprland.extend (_final: previous: {
    # Apply the resume fix within the compositor and plugin package set.
    aquamarine = previous.aquamarine.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/aquamarine-dead-framebuffer.patch ];
    });
  });
  kernel = held "linux_latest" pkgs;
}
