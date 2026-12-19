# Optional Easy Anti-Cheat v2 boot for Fortnite, next to the regular
# Lanzaboote boot. With the flag on, nixos-eac builds a second system from this
# configuration with CachyOS's signed kernel; `sudo eac-boot` boots it once.
# With it off, the system is unchanged. See eac.md for the procedure.
{
  config,
  inputs,
  lib,
  ...
}:
{
  # nixos-eac's own configuration is inert while eac.enable is false.
  imports = [ inputs.nixos-eac.nixosModules.default ];

  options.phoenix.gaming.eac.enable = lib.mkEnableOption ''
    the one-shot Easy Anti-Cheat boot (CachyOS's signed kernel) for Fortnite;
    the regular boot stays the default'';

  config.eac = {
    inherit (config.phoenix.gaming.eac) enable;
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
