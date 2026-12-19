# Evaluate in a Git-visible source; never starts services or copies disk data.
let
  flake = builtins.getFlake ("git+file://" + toString ../..);
  lib = flake.inputs.nixpkgs.lib;
  old = flake.nixosConfigurations.metal.config;
  new = flake.nixosConfigurations.metal-4tb.config;
  vm = flake.nixosConfigurations.vm.config;
  eacHost = (flake.nixosConfigurations.metal-4tb.extendModules {
    modules = [ { phoenix.gaming.eac.enable = lib.mkForce true; } ];
  }).config;
  eac = eacHost.system.build.eacSystem.config;
  held = (flake.nixosConfigurations.metal-4tb.extendModules {
    modules = [ { services.phoenixUpdates.enable = lib.mkForce false; } ];
  }).config;
  policy = c: builtins.fromJSON c.system.build.phoenixAuthorizationPolicy.text;
  # Inspect generated JSON without realizing its package output contexts.
  runner = c: builtins.fromJSON (builtins.unsafeDiscardStringContext c.system.build.phoenixUpdateRunnerConfig.text);
in
assert old.phoenix.target == "metal" && (policy old).target == "metal";
assert old.fileSystems."/".device == "/dev/disk/by-uuid/e9d1b391-3f86-4254-9970-aa47df230474";
assert vm.phoenix.target == "vm" && (policy vm).target == "vm";
assert new.phoenix.target == "metal-4tb" && (policy new).target == "metal-4tb";
assert (runner new).target == "metal-4tb" && (runner held).target == "metal-4tb";
assert new.services.phoenixUpdates.enable && !held.services.phoenixUpdates.enable;
assert new.services.syncthing.enable;
assert !(new.systemd.services.syncthing.unitConfig ? ConditionPathExists);
assert !(new.systemd.services.syncthing-init.unitConfig ? ConditionPathExists);
assert new.systemd.timers.phoenix-updates.timerConfig.Unit == "phoenix-updates.service";
assert new.networking.hostName == "phoenix" && new.users.mutableUsers;
assert new.security.pam.u2f.control == "sufficient";
assert !new.boot.loader.efi.canTouchEfiVariables;
assert new.fileSystems."/".device == "/dev/mapper/luks-d9756988-1532-4903-b6d9-6e89735248f7";
assert new.fileSystems."/home".device == new.fileSystems."/".device;
assert new.fileSystems."/nix".device == new.fileSystems."/".device;
assert builtins.elem "subvolid=5" new.fileSystems."/".options;
assert builtins.elem "subvol=home" new.fileSystems."/home".options;
assert builtins.elem "subvol=nix" new.fileSystems."/nix".options;
assert new.fileSystems."/boot".device == "/dev/disk/by-uuid/B4E3-63E5";
assert map (item: item.device) new.swapDevices == [ "/dev/mapper/luks-8c5388a9-cb79-4c29-8de1-65cf542437e1" ];
assert builtins.length (builtins.attrNames new.boot.initrd.luks.devices) == 2;
assert new.boot.initrd.luks.devices."luks-d9756988-1532-4903-b6d9-6e89735248f7".device == "/dev/disk/by-uuid/d9756988-1532-4903-b6d9-6e89735248f7";
assert new.boot.initrd.luks.devices."luks-8c5388a9-cb79-4c29-8de1-65cf542437e1".device == "/dev/disk/by-uuid/8c5388a9-cb79-4c29-8de1-65cf542437e1";
assert new.boot.lanzaboote.enable && !new.boot.loader.systemd-boot.enable && !(old.boot ? lanzaboote);
assert new.boot.lanzaboote.autoEnrollKeys.includeMicrosoftKeys && !new.boot.lanzaboote.autoEnrollKeys.autoReboot;
assert new.boot.lanzaboote.settings.editor == false && new.boot.lanzaboote.settings.secure-boot-enroll == "force";
assert builtins.all (d: d.crypttabExtraOpts == [ "tpm2-device=auto" ]) (builtins.attrValues new.boot.initrd.luks.devices);
# EAC boot: off by default (no second system); when on, one-shot only, no
# firmware writes from activation, regular boot unchanged.
assert !new.eac.enable && !(new.system.build ? eacSystem) && !(old ? eac);
assert eacHost.eac.enable && !eacHost.eac.default && !eacHost.eac.autoEnrollKeys.enable;
assert eacHost.programs.coolercontrol.enable && eacHost.hardware.nvidia.package.version == "595.99.02";
assert builtins.all (item: item.assertion) eacHost.assertions;
assert lib.hasInfix "cachyos-eac" eac.boot.kernelPackages.kernel.modDirVersion;
assert !eac.programs.coolercontrol.enable && !(eac.systemd.services ? phoenix-nct6687-sleep);
assert eac.hardware.nvidia.open && eac.boot.kernelPatches == [ ];
assert builtins.all (item: item.assertion) eac.assertions;
assert builtins.all (item: item.assertion) new.assertions;
assert builtins.all (item: item.assertion) held.assertions;
{ passed = true; }
