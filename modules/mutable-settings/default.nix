{ config, lib, pkgs, user, ... }:
let
  files = builtins.attrValues config.home-manager.users.${user.name}.phoenix.mutableSettings.files;
in
{
  # NixOS activation reasserts the new generation's settings. At boot the HM
  # service only initializes absent files, preserving writable experiments.
  system.activationScripts.mutableApplicationSettings = lib.mkIf (files != [ ]) {
    deps = [ "users" ];
    text = ''
      case "''${NIXOS_ACTION:-}" in
        switch|test)
          # Activation snippets share a shell; isolate errexit so an earlier
          # writer failure cannot be hidden by a later successful write.
          (
            set -e
            ${lib.concatMapStringsSep "\n" (
              file:
              "${pkgs.util-linux}/bin/runuser -u ${lib.escapeShellArg user.name} -- ${file.reassert}"
            ) files}
          )
          ;;
      esac
    '';
  };
  systemd.services."home-manager-${user.name}".environment.PHOENIX_PRESERVE_MUTABLE_BASELINES = "1";
}
