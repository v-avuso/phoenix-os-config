# hypr-persist

Windows come back to their places after a reboot, using
[hypr-persist](https://github.com/ngamber/hypr-persist) with local [patches](patches/README.md).
It starts missing apps again and rebuilds the tiling. It does not continue running
programs and is no backup.

## Saving

State is private, in `~/.local/state/phoenix-hypr-persist`; Nix never changes it.
It is saved every two minutes and before logout, reboot or power-off from the
Caelestia menu, while the windows still exist. `phoenix.hyprPersist.launchCommands`
fixes the start command of apps that must not be guessed.

## Restore behavior

- Layout restore reconstructs dwindle splits from saved geometry. The pinned
  upstream closes the first window of a class as a "splash" when a second one
  opens within 800 ms, which would close a real browser window. The local
  [patch](patches/README.md) limits that to
  `rules.splash_supersede` (Discord).
- `phoenix.hyprPersist.identity` maps a window class to a title regex. The
  patch saves the extracted token and, after restore, moves each window to the
  workspace saved for its token. The
  [Firefox window identity](../firefox-window-identity/README.md)
  integration uses it for Firefox.
- Windows on special workspaces, such as Discord and Psysonic, return there. The restore
  closes those workspaces at the end, so a login does not start with an overlay.
