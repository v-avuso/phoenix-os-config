# Concrete Hyprland adapter for Phoenix Kando; no other desktop is implied.
{ config, pkgs }:
let
  cfg = config.phoenix.kando;
  hypr = cfg.hyprland;
  recoverShortcuts = pkgs.writeShellApplication {
    name = "phoenix-kando-recover-shortcuts";
    runtimeInputs = [
      hypr
      pkgs.jq
      pkgs.systemd
      pkgs.coreutils
    ];
    text = builtins.readFile ./recover-shortcuts.sh;
  };
in
{
  sessionTarget = "hyprland-session.target";
  shortcutRecoveryService = {
    Unit = {
      Description = "Recover missing Kando shortcuts in Hyprland";
      PartOf = [ "hyprland-session.target" ];
    };
    Service = {
      ExecStart = "${recoverShortcuts}/bin/phoenix-kando-recover-shortcuts";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };
  commands = {
    closeWindow = "${hypr}/bin/hyprctl dispatch 'hl.dsp.window.close()'";
  };
  lua = ''
    ${if cfg.gameBypass or true then ''
    local configureKandoShortcuts = dofile("${./shortcuts.lua}")
    configureKandoShortcuts(${cfg.isGameWindow}, ${builtins.toJSON (cfg.gameButtons or "mouse")})
    '' else ''
    hl.bind("F23", hl.dsp.global("menu.kando.Kando:global-menu"), { transparent = true })
    hl.bind("F24", hl.dsp.global("menu.kando.Kando:contextual-menu"), { transparent = true })
    ''}
    hl.window_rule({
      name = "phoenix-kando",
      match = { class = "^menu[.]kando[.]Kando$", title = "^Kando Menu$" },
      no_blur = true, opaque = true, move = {0, 0}, size = {"100%", "100%"},
      rounding = 0, border_size = 0, no_anim = true, float = true, pin = true, stay_focused = true,
    })
  '';
}
