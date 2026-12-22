# Build Developer Edition with Phoenix's add-on trust (allowlist policy plus
# addon-integrity.js) for a fixture add-on, and a probe; nothing is installed.
# Run modules/apps/firefox/tests/addon-trust.sh, which builds this file.
let
  flake = builtins.getFlake ("git+file://" + toString ../../../..);
  pkgs = flake.inputs.nixpkgs-unstable.legacyPackages.x86_64-linux;
  build = pkgs.callPackage ../own-addons/build.nix { };
  fixture = build ./fixture-addon;
  xpi = "${fixture}/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}/${fixture.addonId}.xpi";
  integrity = pkgs.replaceVars ../addon-integrity.js {
    expected = builtins.toJSON { ${fixture.addonId} = xpi; };
  };
in
pkgs.runCommand "phoenix-addon-trust-test" { } ''
  mkdir -p $out
  ln -s ${pkgs.firefox-devedition.override {
    extraPrefsFiles = [ "${integrity}" "${./probe.js}" ];
    extraPolicies.ExtensionSettings = {
      "*".installation_mode = "blocked";
      ${fixture.addonId}.installation_mode = "allowed";
    };
  }} $out/firefox
  ln -s ${xpi} $out/fixture.xpi
  echo ${fixture.addonId} > $out/fixture-id
''
