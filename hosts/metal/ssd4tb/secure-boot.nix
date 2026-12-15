# Staged Secure Boot and TPM2 disk unlock for the 4 TB Phoenix SSD.
# Lanzaboote signs systemd-boot and per-generation UKIs. Until the operator
# puts the firmware into Setup Mode, Secure Boot stays off and boot behaves
# as before; see secure-boot.md for the enrollment procedure and recovery.
{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  # Lanzaboote replaces the systemd-boot installer and installs its own
  # signed systemd-boot to the same ESP paths the firmware entry uses.
  boot.loader.systemd-boot.enable = lib.mkForce false;

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # Match the weekly system-profile pruning and bound ESP usage.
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
  boot.initrd.luks.devices = lib.genAttrs [
    "luks-d9756988-1532-4903-b6d9-6e89735248f7" # root
    "luks-8c5388a9-cb79-4c29-8de1-65cf542437e1" # swap (hibernation resume)
  ] (_: { crypttabExtraOpts = [ "tpm2-device=auto" ]; });

  environment.systemPackages = [ pkgs.sbctl ];
}
