{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.phoenix.quickView;
  string = builtins.toJSON;
  # The same menu, theme and toggle behaviour as Caelestia's clipboard history.
  chooser = pkgs.writeShellScript "phoenix-quick-view-choose" ''
    ${pkgs.procps}/bin/pkill -x fuzzel && exit
    index="$(printf '%s\n' "$@" | ${lib.getExe pkgs.fuzzel} --dmenu --index --hide-prompt --lines "$#" --width 30)" || exit 0
    [[ $index =~ ^[0-9]+$ ]] || exit 0
    exec ${cfg.hyprland}/bin/hyprctl eval "phoenix_quick_view_choose($((index + 1)))"
  '';
  # A link such as obsidian://open goes to the app itself.
  launcher =
    name: value:
    pkgs.writeShellScript "phoenix-quick-view-launch-${name}" ''
      [ "$#" -eq 0 ] || exec ${value.command} "$@"
      exec ${cfg.hyprland}/bin/hyprctl eval 'phoenix_quick_view_launch(${string name})'
    '';
  app =
    name: value:
    "{ "
    + lib.concatStringsSep ", " (
      [
        "name = ${string name}"
        "key = ${string value.key}"
        "class = ${string value.class}"
        "command = ${string value.command}"
      ]
      ++ lib.optional (value.instance != null) "instance = ${string value.instance}"
      ++ lib.optional (value.desktopEntry != null) "stays = true"
    )
    + " },";
in
{
  options.phoenix.quickView = {
    apps = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            key = lib.mkOption {
              type = lib.types.str;
              example = "SUPER + C";
              description = "Shortcut that shows the app and sends it back.";
            };
            class = lib.mkOption {
              type = lib.types.str;
              description = "Exact window class.";
            };
            command = lib.mkOption {
              type = lib.types.str;
              description = "Starts the app when it has no window.";
            };
            icon = lib.mkOption {
              type = lib.types.str;
              description = "Material symbol for the bar.";
            };
            instance = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Lua pattern for the part of the title that tells several windows apart.";
            };
            desktopEntry = lib.mkOption {
              type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
              default = null;
              description = ''
                For an app that lives in the view until the launcher brings it to a workspace:
                the `id` of its desktop entry and the fields that replace it, without `exec`.
              '';
            };
          };
        }
      );
      default = { };
      description = "Apps to show over the current workspace, by special workspace name.";
    };
    hyprland = lib.mkOption {
      type = lib.types.package;
      default = pkgs.hyprland;
      defaultText = lib.literalExpression "pkgs.hyprland";
      description = "Package of the running Hyprland, for its hyprctl.";
    };
    lua = lib.mkOption {
      type = lib.types.lines;
      readOnly = true;
      description = "Hyprland configuration of this module.";
    };
  };

  config.xdg.desktopEntries = lib.mapAttrs' (
    name: value:
    lib.nameValuePair value.desktopEntry.id (
      removeAttrs value.desktopEntry [ "id" ] // { exec = "${launcher name value} %u"; }
    )
  ) (lib.filterAttrs (_: value: value.desktopEntry != null) cfg.apps);

  config.phoenix.quickView.lua = ''
    dofile("${./quick-view.lua}")({
      chooser = "${chooser}",
      apps = {
        ${lib.concatStringsSep "\n    " (lib.mapAttrsToList app cfg.apps)}
      },
    })
  '';
}
