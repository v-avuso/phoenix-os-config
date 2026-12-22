# Evaluate in a Git-visible source; never starts services or copies disk data.
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  lib = flake.inputs.nixpkgs.lib;
  host = flake.nixosConfigurations.phoenix.config;
  held = (flake.nixosConfigurations.phoenix.extendModules {
    modules = [ { services.phoenixUpdates.enable = lib.mkForce false; } ];
  }).config;
  policy = c: builtins.fromJSON c.system.build.phoenixAuthorizationPolicy.text;
  # Inspect generated JSON without realizing its package output contexts.
  runner = c: builtins.fromJSON (builtins.unsafeDiscardStringContext c.system.build.phoenixUpdateRunnerConfig.text);
  luks = host.boot.initrd.luks.devices;
in
# Commands, updater and deployment policy agree on this machine's name.
assert (policy host).target == host.phoenix.target;
assert (runner host).target == host.phoenix.target && (runner held).target == host.phoenix.target;
assert host.services.phoenixUpdates.enable && !held.services.phoenixUpdates.enable;
assert host.systemd.timers.phoenix-updates.timerConfig.Unit == "phoenix-updates.service";
assert host.services.syncthing.enable;
assert !(host.systemd.services.syncthing.unitConfig ? ConditionPathExists);
assert !(host.systemd.services.syncthing-init.unitConfig ? ConditionPathExists);
assert host.networking.hostName == "phoenix" && host.users.mutableUsers;
assert host.security.pam.u2f.control == "sufficient";
# Every disk is encrypted and unlocks through the TPM, with the passphrase as fallback.
assert lib.hasPrefix "/dev/mapper/luks-" host.fileSystems."/".device;
assert lib.all (path: host.fileSystems.${path}.device == host.fileSystems."/".device) [ "/home" "/nix" ];
assert lib.all (swap: lib.hasPrefix "/dev/mapper/luks-" swap.device) host.swapDevices;
assert builtins.length (builtins.attrNames luks) == 1 + builtins.length host.swapDevices;
assert lib.all (d: d.crypttabExtraOpts == [ "tpm2-device=auto" ]) (builtins.attrValues luks);
assert host.boot.lanzaboote.enable && !host.boot.loader.systemd-boot.enable;
assert host.boot.lanzaboote.autoEnrollKeys.includeMicrosoftKeys && !host.boot.lanzaboote.autoEnrollKeys.autoReboot;
assert host.boot.lanzaboote.settings.editor == false && host.boot.lanzaboote.settings.secure-boot-enroll == "force";
assert !host.boot.loader.efi.canTouchEfiVariables;
assert lib.all (item: item.assertion) host.assertions;
assert lib.all (item: item.assertion) held.assertions;
{ passed = true; }
