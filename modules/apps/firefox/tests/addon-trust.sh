#!/usr/bin/env bash
# Phoenix add-on trust: the declared own add-on loads unsigned; a planted
# add-on, a tampered copy of the declared one, and a staged install do not.
#   modules/apps/firefox/tests/addon-trust.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(nix build --impure --no-link --print-out-paths --file "$here/addon-trust.nix")
id=$(cat "$t/fixture-id")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
run() {  # profile [build] -> probe lines
  MOZ_HEADLESS=1 timeout 90 "$t/${2:-firefox}/bin/firefox-devedition" --headless -no-remote \
    -profile "$1" 2>&1 | grep -a PHOENIX || true
}
profile() {
  local p="$work/$1"; mkdir -p "$p/extensions"
  echo 'user_pref("browser.dom.window.dump.enabled", true);' > "$p/user.js"
  echo 'user_pref("extensions.autoDisableScopes", 0);' >> "$p/user.js"
  echo "$p"
}
fail=0
expect() { if grep -qF -- "$2" <<<"$1"; then echo "ok: $3"; else echo "FAIL: $3"; fail=1; fi; }
reject() { if grep -qF -- "$2" <<<"$1"; then echo "FAIL: $3"; fail=1; else echo "ok: $3"; fi; }

# 1. Declared add-on via its store link, plus a planted unsigned add-on.
p=$(profile declared)
ln -s "$t/fixture.xpi" "$p/extensions/$id.xpi"
( cd "$work" && mkdir planted && cd planted && unzip -q "$t/fixture.xpi" &&
  sed -i "s/$id/planted@phoenix.invalid/" manifest.json && zip -q -r "$p/extensions/planted@phoenix.invalid.xpi" . )
out=$(run "$p"); echo "$out"
expect "$out" "PHOENIX-PROBE $id active=true" "declared unsigned add-on loads"
reject "$out" "planted@phoenix.invalid active=true" "planted add-on stays inactive"
expect "$out" "signatures=false" "signatures off after a clean check"

# 2. Tampered: same ID, regular file instead of the store link; plus a staged install.
p=$(profile tampered)
cp "$t/fixture.xpi" "$p/extensions/$id.xpi"
mkdir -p "$p/extensions/staged"; cp "$t/fixture.xpi" "$p/extensions/staged/$id.xpi"
out=$(run "$p"); echo "$out"
reject "$out" "PHOENIX-PROBE $id active=true" "tampered add-on does not load"
expect "$out" "quarantined $id.xpi" "tampered add-on quarantined"
expect "$out" "quarantined $id.xpi (staged install)" "staged install quarantined"

# 3. Check failure keeps signatures required.
p=$(profile failing)
ln -s "$t/fixture.xpi" "$p/extensions/$id.xpi"
cp "$t/fixture.xpi" "$p/extensions/$id"; touch "$p/phoenix-addon-quarantine"
out=$(run "$p"); echo "$out"
expect "$out" "signatures stay required" "check failure reported"
reject "$out" "PHOENIX-PROBE $id active=true" "unsigned add-on blocked after failure"

# 4. An update replaces the store link. Store files share one timestamp, so
# Firefox does not notice the new version by itself.
p=$(profile updated)
ln -s "$t/fixture.xpi" "$p/extensions/$id.xpi"
out=$(run "$p"); echo "$out"
expect "$out" "PHOENIX-PROBE $id active=true signed=0 version=1.0" "first version loads"
ln -sf "$t/fixture-updated.xpi" "$p/extensions/$id.xpi"
out=$(run "$p" firefox-updated); echo "$out"
expect "$out" "PHOENIX-PROBE $id active=true signed=0 version=2.0" "updated version loads"
exit $fail
