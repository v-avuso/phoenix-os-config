# hypr-persist

Conservative Hyprland session persistence with private state and guarded restore.

Import `default.nix` from Home Manager. Tests and supporting fixtures live in
`tests/`; run commands from the repository root using the [test index](../../tests/README.md).

## Restore behavior

- Layout restore reconstructs dwindle splits from saved geometry. The pinned
  upstream closes the first window of a class as a "splash" when a second one
  opens within 800 ms, which would close a real browser window. The local
  [patch](../../config/update-patches/README.md#session-restore) limits that to
  `rules.splash_supersede` (Discord).
- `phoenix.hyprPersist.identity` maps a window class to a title regex. The
  patch saves the extracted token and, after restore, moves each window to the
  workspace saved for its token. The
  [Firefox window identity](../integrations/firefox-window-identity/README.md)
  integration uses it for Firefox.
