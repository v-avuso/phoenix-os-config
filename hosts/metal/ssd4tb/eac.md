# Easy Anti-Cheat boot (Fortnite)

## Intentions

- Play EAC v2 games such as Fortnite occasionally, without changing the
  everyday boot: the regular Lanzaboote boot stays the default.
- Keep firmware writes manual and visible; keep cooling and disk recovery safe
  in the extra boot.

## Design

[`eac.nix`](eac.nix) imports [nixos-eac](https://github.com/jaxxen-dev/nixos-eac),
pinned in `flake.nix` at a reviewed revision, behind
`phoenix.gaming.eac.enable` (default `false`). With the flag off, the system is
unchanged: no second system, no CachyOS files or boot entry. With it on, every
build also builds a second system from this configuration, tagged `eac`, with
CachyOS's signed `linux-cachyos-eac` kernel, its signed NVIDIA open modules, the matching
NVIDIA userspace driver, lockdown (integrity), signed-module enforcement and nix-ld.
`sudo eac-boot` copies that system to the ESP behind CachyOS's signed
systemd-boot and boots it once; a plain reboot returns to the regular system.

- **Choices:** `eac.default` off (one-shot boots only) and
  `eac.autoEnrollKeys` off: the operator runs `sudo eac-setup` once instead,
  which shows its PCR 7 and MSI checks before writing `db`.
- **Components in the EAC system:** NCT6687D fan control is left out (unsigned
  module), so the NCT6687 firmware curves and the GPU's own curve control the
  fans, the documented fallback in [fan control](../../../docs/FAN_CONTROL.md).
  The WCN7850 RX-buffer kernel backport is absent (CachyOS's kernel can't be
  patched). The NVIDIA driver follows nixos-eac's pin, not the regular 595.99.02.
- **Launcher:** the [Epic Games Launcher](../../../modules/apps/games/epic-games-launcher/README.md)
  is always installed, independent of the flag. Its data and installed games
  live in the home directory (app data under `~/.local/share/com.epicgames.eglv2`,
  games in the folder chosen in its install dialog), so neither the flag nor a
  generation rollback removes them.
- **Rejected:** GeForce Now (operator preference); `eac.default` (every boot
  would run the less-verified EAC chain).

## Trust and limits

- Adds CachyOS's EAC CA to firmware `db`: the firmware then starts anything
  CachyOS signs. `db` already trusts Microsoft's third-party CA, so the exposure
  is similar but new in kind. Kernel and loader are CachyOS binaries pinned by
  hash.
- In the EAC boot, initrd and kernel command line are measured but not signed.
- EAC's closed-source root service (`easyanticheat_eos`) installs itself via
  pkexec on the first game launch and can read everything while a game runs.
  Treat the EAC boot as gaming-only: don't unlock KeePassXC there.
- The EAC boot measures a different PCR 7, so it always asks for the LUKS
  passphrase. Adding the CA also changes the regular PCR 7.
- nixos-eac is a young, single-tester community flake. Advancing its pin
  (CachyOS kernel/driver bumps) needs a diff review.
- Deploy only from the regular boot. In the EAC boot use boot staging only,
  never `switch`/`test`: activating the regular system on CachyOS's kernel
  mismatches the NVIDIA driver until reboot.

## Procedure

1. Finish [Secure Boot](secure-boot.md) steps 1–4 (keys enrolled,
   `bootctl status` shows `Secure Boot: enabled (user)`).
2. **Firmware (MSI):** under Secure Boot, set the Image Execution Policy to
   *Deny Execute* for every device type (or Secure Boot mode to the strictest
   setting); otherwise the board starts unverified files and EAC refuses the
   boot. Keep the IOMMU enabled (it is: ACPI IVRS present).
3. Set `phoenix.gaming.eac.enable = true;` in [`configuration.nix`](configuration.nix)
   and deploy (`phoenix-switch`).
4. `sudo eac-setup`: appends the CachyOS EAC CA to `db` (backups in
   `/var/lib/nixos-eac`) and creates the `NixOS EAC` firmware entry. Doing this
   before Secure Boot step 5 (TPM binding) avoids re-enrolling the TPM.
5. In the regular boot, start **Epic Games Launcher**, sign in, install
   Fortnite.
6. `sudo eac-boot`, type the LUKS passphrase, log in, then `sudo eac-status`.
7. Start Fortnite from the launcher; approve EAC's one-time Polkit prompt.
   Use the **DirectX 12** rendering mode, not Performance (it hangs NVIDIA GPUs
   while a match loads).
8. Reboot to return to the regular system.

## Removal

To stop building the EAC system, set the flag back to `false`; the launcher
and games stay; a CA that `eac-setup` added stays in `db`. To remove it
entirely, follow nixos-eac's README "Removing nixos-eac" (remove the CA from
`db`, delete the firmware entry and ESP files), then remove `./eac.nix` from
`configuration.nix` and the flake input.
