# A computer known only by its generated hardware file must get a complete system.
let
  flake = builtins.getFlake ("git+file://" + toString ../..);
  inherit (flake.inputs.nixpkgs) lib;
  host = lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = {
      inputs = flake.inputs // { self = flake; };
      user = import ../../config/user.nix { inherit lib; };
    };
    modules = [
      ../../desktop
      ../../modules
      {
        fileSystems."/" = {
          device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
          fsType = "ext4";
        };
      }
    ];
  };
in
builtins.stringLength host.config.system.build.toplevel.drvPath > 0
