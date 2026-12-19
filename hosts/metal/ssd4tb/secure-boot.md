# Secure Boot and TPM2 disk unlock

## Intentions

- Boot unattended to the login screen: the TPM releases the LUKS keys only
  while the firmware enforces Secure Boot with Phoenix's own keys (PCR 7).
- Keep the LUKS passphrase as a permanent fallback; never wipe it.
- Stay recoverable: any firmware, key or PCR 7 change falls back to the
  passphrase prompt instead of failing to boot.

## Design

[`secure-boot.nix`](secure-boot.nix) replaces the systemd-boot installer with
[Lanzaboote](https://github.com/nix-community/lanzaboote) v1.2.0. It installs a
signed systemd-boot to the same ESP paths the firmware entry already uses and
one signed UKI per generation (last 20, matching the weekly profile pruning).

- **Keys:** `generate-sb-keys.service` creates root-only keys in
  `/var/lib/sbctl` on the first boot. Until then installs are unsigned.
- **Enrollment:** `prepare-sb-auto-enroll.service` exports PK/KEK/db (with
  Microsoft keys for GPU option ROMs and Windows) to `/boot/loader/keys/auto`.
  systemd-boot (`secure-boot-enroll force`) enrolls them only when the firmware
  is in Setup Mode; in user mode the files are inert.
- **Unlock:** both LUKS volumes (root, swap) use `tpm2-device=auto`.
  Without an enrolled TPM2 token or with a changed PCR 7, systemd-cryptsetup
  falls back to the passphrase.
- **Hardening:** the boot-menu command-line editor is off.
- **Rejected:** Lanzaboote's measured-boot/pcrlock mode caps the menu at four
  generations; PCR 7 alone keeps rollback depth and survives updates.

Known limit: PCR 7 binds to the Secure Boot policy, not the exact boot chain.
Binding PCR 15 (volume-key measurement) would block a forged-root-partition
attack and is a possible follow-up.

## Enrollment procedure

1. **Stage:** deploy with `phoenix-boot`; the running system is unchanged.
2. **First reboot (Secure Boot still off):** the passphrase prompt appears as
   before. Afterwards check `sudo sbctl status`, `sudo sbctl verify` and
   `ls /boot/loader/keys/auto`. Remove the stale systemd-boot entries:
   `sudo rm /boot/loader/entries/nixos-generation-*.conf`.
3. **Firmware (MSI Click BIOS):** reboot into the firmware setup. Under
   Settings, Security, Secure Boot set the mode to *Custom*, open Key
   Management, delete only the **Platform Key (PK)**
   to enter Setup Mode, and set Secure Boot to *Enabled*. Do **not**
   clear all keys: that drops the forbidden-signature database (dbx). Save.
   Optionally set a firmware admin password.
4. **Second boot:** systemd-boot enrolls the keys and reboots. Check
   `bootctl status` shows `Secure Boot: enabled (user)`.
5. **Bind the TPM** (passphrase asked once per volume):
   `sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-uuid/d9756988-1532-4903-b6d9-6e89735248f7`
   and the same for `8c5388a9-cb79-4c29-8de1-65cf542437e1`.
6. **Final reboot:** no passphrase prompt; the greeter appears.

## Recovery

- **Passphrase prompt reappears:** PCR 7 changed (firmware update, Secure Boot
  toggled, keys changed). Type the passphrase, then re-bind with
  `--wipe-slot=tpm2` added to the step 5 command.
- **Signed boot fails:** disable Secure Boot in the firmware; the passphrase
  unlocks as before. The NixOS installer and the old SSD's unsigned
  systemd-boot also need Secure Boot off.
- **Undo:** `sudo systemd-cryptenroll --wipe-slot=tpm2 <device>` per volume,
  restore factory keys in the firmware, and remove `secure-boot.nix`.
- **ESP full or corrupted:** see Lanzaboote's troubleshooting guide.
- **Windows BitLocker** (if used) asks for its recovery key once after the key
  change.

## Easy Anti-Cheat boot

The optional Fortnite boot adds CachyOS's CA to `db`, which changes PCR 7.
Run its `eac-setup` before step 5; see [eac.md](eac.md).
