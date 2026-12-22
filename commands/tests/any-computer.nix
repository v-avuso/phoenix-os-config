# A computer known only by its generated hardware file must get a complete system.
# Run: nix eval --impure --file commands/tests/any-computer.nix desktop (or: server)
let
  flake = builtins.getFlake ("git+file://" + toString ../..);
  inherit (flake.inputs.nixpkgs) lib;
  system =
    modules:
    (lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {
        inputs = flake.inputs // { self = flake; };
        user = import ../../config/user.nix { inherit lib; };
      };
      modules = modules ++ [
        ../../modules
        {
          fileSystems."/" = {
            device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
            fsType = "ext4";
          };
        }
      ];
    }).config;
  complete = c: builtins.stringLength c.system.build.toplevel.drvPath > 0;
in
{
  desktop =
    let
      computer = system [ ../../desktop ];
    in
    assert complete computer;
    # The deployment policy knows only the Phoenix PC; elsewhere the updater would fail every evening.
    assert !(computer.systemd.timers ? phoenix-updates);
    true;
  # Without the desktop, and with the optional game module.
  server = complete (system [ { phoenix.wow.enable = true; } ]);
}
