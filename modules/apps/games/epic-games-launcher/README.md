# Epic Games Launcher

Packages Epic's official Linux launcher (preview, AppImage build). The games
module always installs it. Easy Anti-Cheat games such as Fortnite also need a
signed-kernel boot, which is not on `main` yet (branch `feat/fortnite-eac`).

- **Source:** the versioned build that the unversioned installer link on
  <https://launcher.epicgames.com/> redirects to, pinned by hash (Epic
  publishes no checksum, so the pin is the first download's hash).
- **Runtime:** `appimageTools.wrapType2` FHS env with 32-bit libraries and
  Python. The launcher downloads GE-Proton itself (SHA-512 checked) and runs
  Windows games with it, without Steam's runtime.
- **Updates:** the launcher's self-updater can't replace a Nix store file.
  When Epic requires a newer launcher, follow the installer link's redirect
  (`curl -sI` the AppImage link) for the new version and build hash, then
  update `version`, the URL suffix and `hash` in [`package.nix`](package.nix).
- **Unknowns:** launching a Proton game from this FHS env has not been tested
  on Phoenix yet; if a game fails to start, check the launcher's logs under
  `~/.local/share` and missing libraries first.
