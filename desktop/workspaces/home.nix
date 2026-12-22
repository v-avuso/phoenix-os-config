{
  config,
  lib,
  pkgs,
  ...
}:
let
  output =
    type: description:
    lib.mkOption {
      inherit type description;
      readOnly = true;
    };
  cfg = config.phoenix.workspaces;
  hyprPkgs = cfg.hyprlandPackages;
  hyprctl = "${hyprPkgs.hyprland}/bin/hyprctl";
  overview = import ./overview.nix { pkgs = hyprPkgs; };
  ranges = lib.mapAttrsToList (monitor: range: {
    inherit monitor;
    inherit (range) first;
    count = cfg.count;
  }) cfg.monitors;
  ids = lib.concatMap (r: lib.range r.first (r.first + r.count - 1)) ranges;
  lua = ''
    local configureOverview = dofile("${./overview.lua}")
    configureOverview("${hyprPkgs.hyprland.version}", "${overview}/lib/libhyprexpo.so", {
      dynamic_grid = 1, fill_gaps = 0, mru_sort = 0, skip_empty = 0,
      workspace_method = "${
        lib.concatMapStringsSep ", " (r: "${r.monitor} first ${toString r.first}") ranges
      }",
      drag_drop_enable = 1, show_workspace_numbers = 1,
    })
    ${lib.concatMapStringsSep "\n" (
      r:
      lib.concatMapStringsSep "\n" (id: ''
        hl.workspace_rule({ workspace = "${toString id}", monitor = "${r.monitor}",
          persistent = true${lib.optionalString (id == r.first) ", default = true"} })
      '') (lib.range r.first (r.first + r.count - 1))
    ) ranges}
    local configureWorkspaceNavigation = dofile("${./navigation.lua}")
    configureWorkspaceNavigation({
      ${lib.concatMapStringsSep "\n" (
        r: ''["${r.monitor}"] = { first = ${toString r.first}, count = ${toString r.count} },''
      ) ranges}
    })
  '';
in
{
  options.phoenix.workspaces = {
    count = lib.mkOption {
      type = lib.types.ints.between 1 7;
      default = 5;
      description = "Overview slots per monitor.";
    };
    monitors = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            first = lib.mkOption { type = lib.types.ints.positive; };
          };
        }
      );
      default = { };
      description = "Monitor names and their dedicated workspace ranges.";
    };
    hyprlandPackages = lib.mkOption {
      type = lib.types.pkgs;
      default = pkgs;
      defaultText = lib.literalExpression "pkgs";
      description = "Package set of the running Hyprland; the overview plugin must match it.";
    };
    lua = output lib.types.lines "Hyprland configuration of this module.";
    overviewCommand = output lib.types.str "Command showing the workspace overview.";
    nextCommand = output lib.types.str "Command switching to the monitor's next workspace.";
    previousCommand = output lib.types.str "Command switching to the monitor's previous workspace.";
  };
  config = {
    assertions = [
      {
        assertion = builtins.length ids == builtins.length (lib.unique ids);
        message = "Monitor workspace ranges must not overlap.";
      }
    ];
    phoenix.workspaces = {
      inherit lua;
      overviewCommand = ''${hyprctl} eval 'hl.plugin.hyprexpo.expo("on all")' '';
      nextCommand = "${hyprctl} eval 'phoenix_workspace_step(1)'";
      previousCommand = "${hyprctl} eval 'phoenix_workspace_step(-1)'";
    };
    home.packages = [ overview ];
  };
}
