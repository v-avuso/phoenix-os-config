# Firefox window identity

## Intentions

Return each Firefox window to its own workspace after a reboot. Firefox
restores all of its windows from one launch, so session restore cannot tell
them apart by class, and titles repeat and change. Keep the identity
invisible, persistent across restarts and owned by Firefox's own session.

## How it works

- [`window-identity.js`](window-identity.js) runs as Firefox autoconfig in
  every profile. After startup restore it gives each browser window the
  smallest free number, stores it with `SessionStore.setCustomWindowValue`
  and writes it as the window title preface: U+2063, the number in binary as
  U+200B/U+200C, U+2063. These characters are invisible. A window reopened
  from history keeps its number unless a live window already uses it.
- [`default.nix`](default.nix) adds the script through
  `phoenix.firefox.autoConfigFiles` and the matching title regex through
  `phoenix.hyprPersist.identity`. Hypr-persist saves only the extracted
  token, never titles, and moves windows to the workspace saved for their
  token after restore.

## Decisions

- Autoconfig instead of a WebExtension: release Firefox loads only signed
  extensions, and signing a private extension adds an AMO dependency. The
  script uses only Firefox's session store and title preface.
- Invisible instead of visible markers, so window titles and the bar stay
  unchanged.
- The token is matched by title so hypr-persist stays application-neutral.
  This module owns the Firefox/Hyprland coupling.

## Usage and checks

Restart Firefox once after deploying so the script loads, place its windows,
and let hypr-persist save (every two minutes and at logout). Later reboots
restore each window to its saved workspace.

Probe the script in a disposable headless profile. It reports each window's
identity, opens two windows, quits, and the second run must report the same
identities:

```bash
nix build --impure --file home/integrations/firefox-window-identity/tests/firefox.nix --no-link --print-out-paths
```

See [`tests/firefox.nix`](tests/firefox.nix) for the run commands. The
headless probe does not cover the compositor; reboot acceptance does.
