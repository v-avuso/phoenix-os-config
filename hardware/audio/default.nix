{ config, lib, pkgs, ... }:

let
  cfg = config.phoenix.hardware.audio;
  # PipeWire writes PCI addresses with underscores in node names.
  nodeAddress = builtins.replaceStrings [ ":" ] [ "_" ];
  alc897CombinedProfileSet = pkgs.runCommand "alc897-combined-profile-set.conf" { } ''
    cat ${pkgs.pipewire}/share/alsa-card-profile/mixer/profile-sets/default.conf > "$out"
    cat >> "$out" <<'PROFILE'

[Profile output:analog-stereo+output:iec958-stereo]
description = Analog Stereo Output + Digital Stereo (IEC958) Output
output-mappings = analog-stereo iec958-stereo
priority = 1000
PROFILE
  '';
in
{
  options.phoenix.hardware.audio = {
    card = lib.mkOption {
      type = lib.types.str;
      example = "0000:10:00.6";
      description = "PCI address of the ALC897 sound card; `lspci -D` lists it.";
    };
    unusedCard = lib.mkOption {
      type = lib.types.str;
      example = "0000:01:00.1";
      description = "PCI address of the graphics card's sound device, which is hidden.";
    };
  };

  config = {
    # The HDA driver mirrors the analog stream to S/PDIF whenever the S/PDIF PCM
    # is closed ("IEC958 Default PCM"). The Speakers sink suspends when idle, so
    # starting playback on Headphones (e.g. a browser video) leaked to the
    # speakers at full digital volume, outside the Headphones volume control.
    # The switch is kernel state: reapply it whenever the card (re)appears.
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="sound", KERNEL=="controlC*", KERNELS=="${cfg.card}", RUN+="${pkgs.alsa-utils}/bin/amixer -q -c %n cset name='IEC958 Default PCM Playback Switch' off"
    '';

    services.pipewire.wireplumber.extraConfig."51-ryzen-outputs" = {
      "monitor.alsa.rules" = [
        {
          matches = [
            { "device.bus-path" = "pci-${cfg.card}"; }
          ];
          actions."update-props" = {
            "api.alsa.use-acp" = true;
            "device.profile-set" = "${alc897CombinedProfileSet}";
            "device.profile" = "output:analog-stereo+output:iec958-stereo";
          };
        }
        {
          matches = [
            { "node.name" = "alsa_output.pci-${nodeAddress cfg.card}.analog-stereo"; }
          ];
          actions."update-props" = {
            "node.description" = "Headphones";
          };
        }
        {
          matches = [
            { "node.name" = "alsa_output.pci-${nodeAddress cfg.card}.iec958-stereo"; }
          ];
          actions."update-props" = {
            "node.description" = "Speakers";
          };
        }
        {
          matches = [
            { "device.name" = "alsa_card.pci-${nodeAddress cfg.unusedCard}"; }
          ];
          actions."update-props" = {
            "device.disabled" = true;
          };
        }
      ];
    };
  };
}
