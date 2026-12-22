# Evaluate the adapter without a system build or copying the checkout into store.
{ nixpkgsPath, gameBypass ? true, gameButtons ? "mouse" }:
let
  upstreamLib = import (nixpkgsPath + "/lib");
  lib = upstreamLib;
  package = name: { outPath = "/nix/store/fixture-${name}"; };
  pkgs = {
    stdenv.hostPlatform.system = "x86_64-linux";
    kando = (package "kando") // {
      version = "2.3.0";
      overrideAttrs = f: (package "kando-held") // (f { patches = [ ]; });
    };
    foot = package "foot";
    xdg-utils = package "xdg-utils";
    pwvucontrol = package "pwvucontrol";
    python3 = package "python3";
    coreutils = package "coreutils";
    systemd = package "systemd";
    makeWrapper = package "makeWrapper";
    # Synthetic files are parsed directly below, not realised as store outputs.
    writeText = name: text: (package name) // { text = builtins.unsafeDiscardStringContext text; };
    writeShellScript = name: text: (package name) // { inherit text; };
    symlinkJoin = args: (package args.name) // args;
  };
  module = import ../home.nix {
    inherit lib pkgs;
    config = {
      phoenix.kando = {
        enable = true;
        inherit gameBypass gameButtons;
        hyprland = package "hyprland";
        isGameWindow = "phoenixIsGameWindow";
        blankCommand = "/nix/store/fixture-blank/bin/blank";
        overviewCommand = "hyprctl eval overview";
        nextCommand = "hyprctl eval next";
        previousCommand = "hyprctl eval previous";
      };
      xdg.configHome = "/home/fixture/.config";
      home.homeDirectory = "/home/fixture";
      phoenix.mutableSettings.files = lib.mapAttrs (name: _: {
        reassert = "reassert ${name}";
      }) c.phoenix.mutableSettings.files;
    };
  };
  c = module.config.content;
in
{
  settings = builtins.fromJSON c.phoenix.mutableSettings.files."kando/config.json".source.text;
  menus = builtins.fromJSON c.phoenix.mutableSettings.files."kando/menus.json".source.text;
  wrapper = (builtins.head c.home.packages).postBuild;
  lua = c.phoenix.kando.lua;
  service = c.systemd.user.services.kando;
}
