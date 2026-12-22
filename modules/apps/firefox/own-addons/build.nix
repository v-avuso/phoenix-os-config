# Package an own WebExtension source directory as a Home Manager Firefox
# extension: $out/share/mozilla/extensions/<firefox app id>/<addonId>.xpi with
# passthru.addonId, the layout `programs.firefox.profiles.*.extensions.packages`
# expects. The add-on ID and version come from the source manifest.json. Every
# package carries the shared Phoenix logo as phoenix-logo.svg at its root.
{ lib, runCommand, zip }:

src:
let
  manifest = builtins.fromJSON (builtins.readFile (src + "/manifest.json"));
  addonId = manifest.browser_specific_settings.gecko.id or
    (throw "${toString src}/manifest.json needs browser_specific_settings.gecko.id");
in
runCommand "firefox-own-addon-${lib.strings.sanitizeDerivationName addonId}-${manifest.version}" {
  nativeBuildInputs = [ zip ];
  passthru = { inherit addonId; };
} ''
  dir="$out/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}"
  mkdir -p "$dir" work
  cp -r ${src}/. work/
  chmod -R u+w work
  cd work
  # Tests and notes stay in the repository, not in the add-on.
  rm -rf tests
  find . -name '*.md' -delete
  cp ${../../../../assets/phoenix-logo.svg} phoenix-logo.svg
  # Deterministic archive: fixed timestamps, sorted entries, no extra fields.
  find . -exec touch -h -d '1980-01-02T00:00:00Z' {} +
  find . -type f | LC_ALL=C sort | zip -X -D -q "$dir/${addonId}.xpi" -@
''
