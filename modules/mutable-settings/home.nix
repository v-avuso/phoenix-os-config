# Applications declare settings files here; see README.md.
{ config, lib, pkgs, ... }:
let
  cfg = config.phoenix.mutableSettings;
in
{
  options.phoenix.mutableSettings = {
    files = lib.mkOption {
      default = { };
      description = "Declared JSON files that applications may also edit, by name.";
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, name, ... }:
          {
            options = {
              source = lib.mkOption {
                type = lib.types.path;
                description = "Declared content.";
              };
              target = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Path below the XDG configuration directory.";
              };
              type = lib.mkOption {
                type = lib.types.enum [
                  "object"
                  "array"
                ];
                default = "object";
                description = "Expected top-level JSON value.";
              };
              reassert = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                description = "Command restoring the declared content.";
              };
            };
            config.reassert = "${cfg.writer} reassert ${config.source} ${
              lib.escapeShellArg "${cfg.directory}/${config.target}"
            } ${config.type}";
          }
        )
      );
    };
    writer = lib.mkOption {
      type = lib.types.path;
      default = import ./writer.nix { inherit pkgs; };
      description = "Program that writes a declared file.";
    };
    directory = lib.mkOption {
      type = lib.types.str;
      default = config.xdg.configHome;
      internal = true;
    };
  };

  config = lib.mkIf (cfg.files != { }) {
    # The declared content stays readable beside the application's own state.
    xdg.dataFile = lib.mapAttrs' (
      name: file: lib.nameValuePair "${name}.nix-baseline" { inherit (file) source; }
    ) cfg.files;
    # Boot initializes missing files but keeps experiments. Direct Home Manager
    # activation and NixOS switch/test reassert the declared content.
    home.activation.phoenixMutableSettings =
      lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]
        ''
          mode=reassert
          if [ "''${PHOENIX_PRESERVE_MUTABLE_BASELINES:-0}" = 1 ]; then mode=preserve; fi
          ${lib.concatMapStringsSep "\n" (
            file:
            ''run ${cfg.writer} "$mode" ${file.source} ${lib.escapeShellArg "${cfg.directory}/${file.target}"} ${file.type}''
          ) (builtins.attrValues cfg.files)}
        '';
  };
}
