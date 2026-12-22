# Run with: nix eval --impure --file modules/desktop-base/tests/desktop-services.nix
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  metal = flake.nixosConfigurations.metal.config;
  vm = flake.nixosConfigurations.vm.config;
  user = import ../../../config/user.nix { inherit (flake.inputs.nixpkgs) lib; };
  sharedServices =
    config:
    config.services.pipewire.enable
    && config.services.upower.enable
    && config.services.power-profiles-daemon.enable;
  metalUserServices = metal.home-manager.users.${user.name}.systemd.user.services;
in
assert sharedServices metal;
assert sharedServices vm;
assert metal.programs.hyprland.enable;
assert metal.services.displayManager.regreet.enable && metal.services.greetd.enable;
assert !metal.services.displayManager.sddm.enable;
assert metal.systemd.user.services ? phoenix-keyring-unlock;
assert vm.services.displayManager.sddm.enable && !vm.services.greetd.enable;
assert metal.system.preSwitchChecks ? phoenixDesktop;
assert !(vm.system.preSwitchChecks ? phoenixDesktop);
assert !metal.services.desktopManager.plasma6.enable;
assert !metal.home-manager.users.${user.name}.programs.plasma.enable;
assert metal.services.displayManager.defaultSession == "hyprland";
assert vm.services.desktopManager.plasma6.enable;
assert vm.home-manager.users.${user.name}.programs.plasma.enable;
assert vm.services.displayManager.defaultSession == "plasma";
assert !(metalUserServices ? phoenix-monitor-layout);
assert !(metalUserServices ? phoenix-monitor-layout-enable);
true
