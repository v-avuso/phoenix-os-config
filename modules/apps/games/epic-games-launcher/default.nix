# Epic's official Linux launcher (preview), from nixpkgs-unstable: the
# maintained recipe follows launcher releases faster than nixos-26.11.
# Return to `pkgs.epic-games-launcher` if stable keeps up.
{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  launcher =
    (import inputs.nixpkgs-unstable {
      system = pkgs.stdenv.hostPlatform.system;
      config.allowUnfreePredicate =
        package:
        builtins.elem (lib.getName package) [
          "epic-games-launcher"
          "epic-games-launcher-unwrapped"
          "steam"
          "steam-unwrapped"
        ];
    }).epic-games-launcher;
in
{
  environment.systemPackages = [ launcher ];
}
