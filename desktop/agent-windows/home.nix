{ config, lib, ... }:
let
  cfg = config.phoenix.agentWindows;
in
{
  options.phoenix.agentWindows = {
    workspace = lib.mkOption {
      type = lib.types.ints.positive;
      default = 5;
      description = "Workspace that receives the windows opened by coding agents.";
    };
    lua = lib.mkOption {
      type = lib.types.lines;
      readOnly = true;
      description = "Hyprland configuration of this module. Load it after other window rules.";
    };
  };
  config.phoenix.agentWindows.lua = ''
    dofile("${./agent-windows.lua}")({ workspace = ${toString cfg.workspace} })
  '';
}
