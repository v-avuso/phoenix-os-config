# Epic Games Launcher

Installs Epic's official Linux launcher (preview) from `nixpkgs-unstable`.
The games module always imports it.

- **Source:** the maintained nixpkgs recipe (Epic's `.deb`, pinned by hash),
  run in Steam's FHS environment. Unstable follows launcher releases faster
  than the stable channel; switch to `pkgs.epic-games-launcher` when stable
  keeps up.
- **Runtime:** the launcher downloads GE-Proton itself and runs Windows games
  with it.
- **Data:** app data and installed games live in the home directory (app data
  under `~/.local/share/com.epicgames.eglv2`, games in the folder chosen in the
  install dialog), outside system generations.

## Fortnite and other Easy Anti-Cheat games

They also need a signed-kernel boot, which is prepared but not in the current
configuration: `46275e5` removed it because the security review denied the
third-party `nixos-eac` flake. To bring it back:

1. Turn on [Secure Boot](../../../../hosts/metal/ssd4tb/secure-boot.md) first.
2. `git revert 46275e5` restores the `nixos-eac` input, `eac.nix`, its flag and
   the guide `hosts/metal/ssd4tb/eac.md`. Keep the current nixpkgs launcher; on
   2026-12-22 only this README conflicted.
3. Review the `nixos-eac` revision and get the operator's approval for it.
4. Follow the restored guide, which also covers enabling the flag.
