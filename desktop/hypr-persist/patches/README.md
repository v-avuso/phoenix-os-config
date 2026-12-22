# Local patches

- [window-identity-splash-allowlist.patch](window-identity-splash-allowlist.patch)
  adds two hypr-persist rules. `rules.identity` saves a per-class title token
  and moves restored windows to the workspace saved for it, so several
  windows of one class (Firefox) keep their workspaces. `rules.splash_supersede`
  limits layout restore's splash closing to listed classes, so a second window
  of the same class no longer closes the first. [The hypr-persist module](../home.nix)
  applies it to 0.1.2 (`31836057`). Upstream has neither option. Both parts
  are written to be offered upstream as separate changes. Remove each part when
  the selected upstream source provides equivalent behavior and the
  [session fixture](../tests/hypr-persist.nix) plus a
  reboot with three Firefox windows on separate monitors pass.
- [quote-restored-commands.patch](quote-restored-commands.patch) quotes saved
  directories, browser profiles and program names, because restored commands run
  through a shell. Processes in another mount namespace, such as sandboxed ones, no
  longer choose a command by their arguments; such an app needs a desktop entry or
  `phoenix.hyprPersist.launchCommands`. Applies on top of the patch above and
  contains its own tests. Remove it when upstream quotes these values itself.
