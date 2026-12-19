# Easy Anti-Cheat v2 boot for Fortnite, next to the regular Lanzaboote boot.
# nixos-eac builds a second system from this configuration with CachyOS's
# signed kernel; `sudo eac-boot` boots it once. See eac.md for the procedure.
{ inputs, ... }:
{
  imports = [
    inputs.nixos-eac.nixosModules.default
    ../../../modules/apps/games/epic-games-launcher
  ];

  eac = {
    enable = true;
    # The regular boot stays the default; the EAC boot is one-shot.
    default = false;
    # No firmware db writes from activation: the operator runs `sudo eac-setup`
    # once, after Secure Boot is on, and sees its PCR 7 and MSI checks.
    autoEnrollKeys.enable = false;
    # The WCN7850 RX-buffer backport (hosts/metal/wifi) cannot be applied to
    # CachyOS's signed kernel; the EAC boot runs without it by design.
    silencedWarnings = [ "kernel-patches" ];
  };
}
