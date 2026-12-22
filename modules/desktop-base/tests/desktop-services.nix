# Run with: nix eval --impure --file modules/desktop-base/tests/desktop-services.nix
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  host = flake.nixosConfigurations.phoenix.config;
  user = import ../../../config/user.nix { inherit (flake.inputs.nixpkgs) lib; };
  sharedServices =
    config:
    config.services.pipewire.enable
    && config.services.upower.enable
    && config.services.power-profiles-daemon.enable;
  userServices = host.home-manager.users.${user.name}.systemd.user.services;
in
assert sharedServices host;
assert host.programs.hyprland.enable;
assert host.services.displayManager.regreet.enable && host.services.greetd.enable;
assert !host.services.displayManager.sddm.enable;
assert host.systemd.user.services ? phoenix-keyring-unlock;
assert host.system.preSwitchChecks ? phoenixDesktop;
assert host.services.displayManager.defaultSession == "hyprland";
assert !(userServices ? phoenix-monitor-layout);
assert !(userServices ? phoenix-monitor-layout-enable);
true
