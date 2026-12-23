# Build Developer Edition with Phoenix's add-on trust (allowlist policy plus
# addon-integrity.js) for a fixture add-on, and a probe; nothing is installed.
# Run modules/apps/firefox/tests/addon-trust.sh, which builds this file.
let
  flake = builtins.getFlake ("git+file://" + toString ../../../..);
  pkgs = flake.inputs.nixpkgs-unstable.legacyPackages.x86_64-linux;
  build = pkgs.callPackage ../own-addons/build.nix { };
  fixture = build ./fixture-addon;
  # The same add-on one version later, as after an update.
  updated = build (pkgs.runCommand "fixture-addon-updated" { } ''
    cp -r ${./fixture-addon} $out
    chmod -R u+w $out
    substituteInPlace $out/manifest.json --replace-fail '"1.0"' '"2.0"'
  '');
  xpi = package: "${package}/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}/${package.addonId}.xpi";
  firefox = package: pkgs.firefox-devedition.override {
    extraPrefsFiles = [
      "${pkgs.replaceVars ../addon-integrity.js {
        expected = builtins.toJSON { ${package.addonId} = xpi package; };
      }}"
      "${./probe.js}"
    ];
    extraPolicies.ExtensionSettings = {
      "*".installation_mode = "blocked";
      ${package.addonId}.installation_mode = "allowed";
    };
  };
in
pkgs.runCommand "phoenix-addon-trust-test" { } ''
  mkdir -p $out
  ln -s ${firefox fixture} $out/firefox
  ln -s ${firefox updated} $out/firefox-updated
  ln -s ${xpi fixture} $out/fixture.xpi
  ln -s ${xpi updated} $out/fixture-updated.xpi
  echo ${fixture.addonId} > $out/fixture-id
''
