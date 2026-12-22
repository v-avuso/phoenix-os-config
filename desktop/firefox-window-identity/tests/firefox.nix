# Build Firefox with window-identity.js plus a test probe; nothing is installed.
#   ff=$(nix build --impure --file home/integrations/firefox-window-identity/tests/firefox.nix --no-link --print-out-paths)
#   p=$(mktemp -d); printf '%s\n' 'user_pref("browser.startup.page", 3);' \
#     'user_pref("browser.dom.window.dump.enabled", true);' \
#     'user_pref("phoenix.test.open", 2);' > "$p/user.js"
#   MOZ_HEADLESS=1 "$ff/bin/firefox" --headless -no-remote -profile "$p" 2>&1 | grep PHOENIX-PROBE
#   sed -i 's/open", 2/open", 0/' "$p/user.js"   # then run again
# Expected: start ["|1|"], end ["|1|","|10|","|11|"], then the same three, in any order, on restart.
let
  flake = builtins.getFlake ("git+file://" + toString ../../../..);
  pkgs = flake.inputs.nixpkgs-unstable.legacyPackages.x86_64-linux;
in
pkgs.firefox.override {
  extraPrefsFiles = [
    "${../window-identity.js}"
    "${./probe.js}"
  ];
}
