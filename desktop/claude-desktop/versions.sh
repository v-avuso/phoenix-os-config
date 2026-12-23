#!/usr/bin/env bash
# Chooses which Claude Desktop starts next. Never touches a running app.
#   current   what the launcher starts; without it, the version of the system build
#   previous  the one before, for the way back
#   held      highest version that must not come back after a rollback
#   failed    version that was skipped, so one problem gives one notice, not one a day
set -euo pipefail

declared=${DECLARED:?} state=${STATE:?}

version() { local name; name=$(basename "$(readlink -f "$1")"); echo "${name##*-}"; }
newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]; }
# The links are garbage collection roots, so both versions stay installed.
point() { nix-store --realise "$2" --add-root "$state/$1" >/dev/null; }
running() { if [ -e "$state/current" ]; then readlink -f "$state/current"; else echo "$declared"; fi; }

# Fail, and with that notify, once per problem and again after a week.
skip() {
  echo "$2"
  if [ "$(cat "$state/failed" 2>/dev/null)" = "$1" ] && [ -z "$(find "$state/failed" -mtime +6)" ]; then exit 0; fi
  echo "$1" >"$state/failed"
  exit 1
}

update() {
  local work now new candidate
  work=$(mktemp -d)
  # shellcheck disable=SC2064
  trap "rm -rf '$work'" EXIT
  export HOME=$work
  cp -r --no-preserve=mode "${PACKAGING:?}" "$work/packaging"

  # The packaging's own updater accepts only what Anthropic's pinned key has signed.
  bash "$work/packaging/scripts/update.sh" ||
    skip signature "No version with a valid signature from Anthropic; keeping $(version "$(running)")."
  new=$(jq -r .version "$work/packaging/sources.json")
  [[ $new =~ ^[0-9]+(\.[0-9]+)+$ ]] || skip signature "Unexpected version number; keeping $(version "$(running)")."

  now=$(running)
  if ! newer "$new" "$(version "$now")"; then rm -f "$state/failed"; echo "Already up to date: $(version "$now")."; exit 0; fi
  if [ -e "$state/held" ] && ! newer "$new" "$(cat "$state/held")"; then
    echo "Waiting for a version after $(cat "$state/held"), which was rolled back."; exit 0
  fi

  candidate=$(nix build --impure --no-link --print-out-paths --file "${BUILD:?}" \
    --argstr packaging "$work/packaging" --argstr nixpkgs "${NIXPKGS:?}") ||
    skip "$new" "Claude $new does not build; keeping $(version "$now")."
  bash "${START_TEST:?}" "$candidate" || skip "$new" "Claude $new does not start; keeping $(version "$now")."

  point previous "$now"
  point current "$candidate"
  rm -f "$state/held" "$state/failed"
  echo "Claude $new starts from the next launch on; $(version "$now") is kept."
}

swap() {
  local now other
  now=$(running) other=$(readlink -f "$state/previous")
  point current "$other"
  point previous "$now"
  echo "Claude $(version "$other") starts from the next launch on. Quit Claude completely, then open it again."
}

rollback() {
  if [ -e "$state/held" ]; then
    echo "Already back on Claude $(version "$(running)"). To return to $(cat "$state/held"): phoenix-claude-rollback --undo"; exit 0
  fi
  [ -e "$state/previous" ] || { echo "There is no earlier version yet." >&2; exit 1; }
  version "$(running)" >"$state/held"
  swap
  echo "Nightly updates skip $(cat "$state/held") and continue with the next newer version."
}

undo() {
  [ -e "$state/held" ] || { echo "Nothing was rolled back." >&2; exit 1; }
  swap
  rm "$state/held"
}

exec 9>"$state/lock"
flock --wait 600 9 || { echo "An update is still running; try again in a few minutes." >&2; exit 1; }
case "${1:-}" in
  update) update ;;
  rollback) rollback ;;
  undo) undo ;;
  *) echo "Usage: versions.sh update|rollback|undo" >&2; exit 2 ;;
esac
