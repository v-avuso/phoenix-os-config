# Run with: nix eval --impure --file modules/security/tests/opensnitch-observation.nix
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  config = flake.nixosConfigurations.phoenix.config;
  rules = config.services.opensnitch.rules;
in
assert config.services.opensnitch.settings.DefaultAction == "allow";
assert config.services.opensnitch.settings.InterceptUnknown == false;
# The daemon runs as root and must not take orders from a desktop program.
assert config.services.opensnitch.settings.Server.Address == "";
assert !config.home-manager.users.${(import ../../../config/user.nix { inherit (flake.inputs.nixpkgs) lib; }).name}.services.opensnitch-ui.enable;
assert builtins.attrNames rules == [ "999-allow-outbound-observation" ];
assert rules."999-allow-outbound-observation".action == "allow";
assert rules."999-allow-outbound-observation" ? created;
assert config.networking.firewall.enable;
assert !config.networking.firewall.allowPing;
true
