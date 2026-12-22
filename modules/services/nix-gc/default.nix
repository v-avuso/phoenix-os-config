# Weekly store cleanup with age-based generation retention. See README.md.
{ config, lib, pkgs, user, ... }:
let
  uid = toString config.users.users.${user.name}.uid;
  nix = config.nix.package.out;
  generations = pkgs.writeShellScript "phoenix-generations" ''
    export PATH=${nix}/bin:$PATH
    exec ${pkgs.python3}/bin/python3 -I ${./generations.py} "$@"
  '';
  # Notify when what remains after a cleanup is still large, or when free space
  # is below one busy week of garbage (about 1 TiB in December 2026).
  maxStoreGiB = 500;
  minFreeGiB = 1024;
  storageCheck = pkgs.writeShellScript "phoenix-storage-check" ''
    set -euo pipefail
    gib=$((1024 * 1024 * 1024))
    store=$(${nix}/bin/nix --extra-experimental-features nix-command path-info --all --size \
      | ${pkgs.gawk}/bin/awk -v gib="$gib" '{ sum += $NF } END { printf "%d", sum / gib }')
    free=$(( $(${pkgs.coreutils}/bin/df --output=avail -B1 /nix/store | ${pkgs.coreutils}/bin/tail -n1) / gib ))
    echo "Nix store: $store GiB after cleanup; free disk space: $free GiB"
    if (( store > ${toString maxStoreGiB} || free < ${toString minFreeGiB} )); then
      exec ${pkgs.libnotify}/bin/notify-send --app-name=Phoenix --urgency=normal \
        "Phoenix storage needs a look" \
        "After the weekly cleanup the Nix store uses $store GiB and $free GiB are free."
    fi
  '';
in
{
  options.phoenix.generations.command = lib.mkOption {
    type = lib.types.package;
    readOnly = true;
    default = generations;
    description = "Program that knows which system generations to keep and to offer at boot.";
  };

  config = {
    nix.gc = {
      automatic = true;
      dates = "Sun *-*-* 21:00:00 Europe/Berlin";
      persistent = true;
    };

    systemd.services.nix-gc = {
      preStart = "${generations} prune";
      unitConfig = {
        OnSuccess = "phoenix-storage-check.service";
        OnFailure = "phoenix-storage-check.service";
      };
    };

    systemd.services.phoenix-storage-check = {
      description = "Notify the desktop user when storage stays large after cleanup";
      serviceConfig = {
        Type = "oneshot";
        User = user.name;
        Group = "users";
        Environment = "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${uid}/bus";
        ExecStart = storageCheck;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = "tmpfs";
        BindReadOnlyPaths = [ "-/run/user/${uid}/bus" ];
      };
    };

    # A boot counts as working once the desktop session has lasted ten minutes.
    systemd.paths.phoenix-record-boot = {
      description = "Wait for the desktop session of this boot";
      wantedBy = [ "multi-user.target" ];
      pathConfig.PathExistsGlob = "/run/user/${uid}/wayland-*";
    };
    systemd.services.phoenix-record-boot = {
      description = "Remember the booted system as working";
      restartIfChanged = false;
      serviceConfig = {
        Type = "exec";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "phoenix-record-boot" ''
          ${pkgs.coreutils}/bin/sleep 600
          exec ${generations} record-boot
        '';
        StateDirectory = "phoenix-generations";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateNetwork = true;
      };
    };
  };
}
