# Facts about the machine, declared once per host and passed on by the wiring.
{ lib, ... }:
let
  option = type: description: lib.mkOption { inherit type description; };
in
{
  options.phoenix.host.monitors = lib.mkOption {
    default = [ ];
    description = "Monitors from left to right. `hyprctl monitors` lists the values.";
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          output = option lib.types.str "Connector, for example DP-1.";
          mode = option lib.types.str "WIDTHxHEIGHT@HZ.";
          position = option lib.types.str "XxY in scaled pixels.";
          scale = option lib.types.number "Size of the interface; 1 is unscaled.";
          firstWorkspace = option lib.types.ints.positive "First workspace that lives on this monitor.";
          primary = lib.mkEnableOption "treating this as the main monitor";
        };
      }
    );
  };
}
