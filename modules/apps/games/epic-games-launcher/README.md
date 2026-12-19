# Epic Games Launcher

Installs Epic's official Linux launcher (preview) from `nixpkgs-unstable`.
The games module always imports it. Easy Anti-Cheat games such as Fortnite
also need a signed-kernel boot, which is not on `main` yet (branch
`feat/fortnite-eac`).

- **Source:** the maintained nixpkgs recipe (Epic's `.deb`, pinned by hash),
  run in Steam's FHS environment. Unstable follows launcher releases faster
  than the stable channel; switch to `pkgs.epic-games-launcher` when stable
  keeps up.
- **Runtime:** the launcher downloads GE-Proton itself and runs Windows games
  with it.
- **Data:** app data and installed games live in the home directory (app data
  under `~/.local/share/com.epicgames.eglv2`, games in the folder chosen in the
  install dialog), outside system generations.
