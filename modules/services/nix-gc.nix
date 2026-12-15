# Weekly unattended store cleanup. Reuses the upstream nix.gc timer/service and
# prunes old system generations first; Home Manager runs as a NixOS module, so
# its generations live inside the system profile and need no separate pruning.
{ config, ... }:
let
  keepGenerations = 20;
in
{
  nix.gc = {
    automatic = true;
    dates = "Sun *-*-* 21:00:00 Europe/Berlin";
    persistent = true;
  };

  systemd.services.nix-gc.preStart = ''
    ${config.nix.package.out}/bin/nix-env -p /nix/var/nix/profiles/system \
      --delete-generations +${toString keepGenerations}
  '';
}
