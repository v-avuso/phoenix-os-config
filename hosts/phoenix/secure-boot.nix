# Staged Secure Boot and TPM2 disk unlock for the Phoenix PC.
# Lanzaboote signs systemd-boot and per-generation UKIs. Until the operator
# puts the firmware into Setup Mode, Secure Boot stays off and boot behaves
# as before; see secure-boot.md for the enrollment procedure and recovery.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.boot.lanzaboote;
  # Root and swap (hibernation resume), as the generated hardware file names them.
  encryptedDevices = map (lib.removePrefix "/dev/mapper/") (
    lib.unique (
      lib.filter (lib.hasPrefix "/dev/mapper/") (
        [ config.fileSystems."/".device ] ++ map (swap: swap.device) config.swapDevices
      )
    )
  );
in
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  # Lanzaboote replaces the systemd-boot installer and installs its own
  # signed systemd-boot to the same ESP paths the firmware entry uses.
  boot.loader.systemd-boot.enable = lib.mkForce false;

  # Upstream fills the menu with the newest generations only. Reserve slots for
  # known-booted ones; if selection fails, fall back to the upstream behavior.
  boot.loader.external.installHook = lib.mkForce (pkgs.writeShellScript "phoenix-lzbt" ''
    set -euo pipefail
    links=$(${config.phoenix.generations.command} menu --limit ${toString cfg.configurationLimit}) \
      || links=$(echo /nix/var/nix/profiles/system-*-link)
    export PATH=${config.systemd.package}/lib/systemd:$PATH
    # shellcheck disable=SC2086 # one word per link
    ${cfg.installCommand} \
      --public-key=${lib.escapeShellArg (toString cfg.publicKeyFile)} \
      --private-key=${lib.escapeShellArg (toString cfg.privateKeyFile)} \
      ${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint} $links
  '');

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # The ESP holds about 21 distinct 45 MB kernel and initrd pairs, so 20
    # entries fit even if every generation brought its own.
    configurationLimit = 20;
    # First boot creates root-only keys; unsigned installs are allowed until
    # then. Enrollment files are staged on the ESP, and systemd-boot enrolls
    # them only while the firmware is in Setup Mode (Microsoft keys included
    # so GPU option ROMs and Windows keep booting).
    autoGenerateKeys.enable = true;
    autoEnrollKeys.enable = true;
    # A cmdline editor would bypass the measured, signed boot path.
    settings.editor = false;
    # Default to a signed UKI, never a stale systemd-boot Type #1 entry left
    # in loader/entries (their kernels are garbage-collected by Lanzaboote).
    settings.default = "nixos-generation-*.efi";
  };

  # Try a TPM2 token first; without an enrolled token or after a PCR 7
  # change, systemd-cryptsetup falls back to the existing passphrase.
  boot.initrd.luks.devices = lib.genAttrs encryptedDevices (_: {
    crypttabExtraOpts = [ "tpm2-device=auto" ];
  });

  # logind rereads the old entries many times a minute and warns about the
  # version text of each. Goes with step 2 of secure-boot.md.
  systemd.services.systemd-logind.serviceConfig.LogFilterPatterns = "~is not a valid version, accepting anyway";

  environment.systemPackages = [ pkgs.sbctl ];
}
