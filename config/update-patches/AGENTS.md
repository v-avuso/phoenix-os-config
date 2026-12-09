# Temporary dependency patches

## Intentions

Keep local fixes only while the selected dependency needs them.

- When adding a patch, record the failure it addresses, its upstream reference
  when available, where it is applied, and the evidence required to remove it.
- Prefer unattended expiry through the
  [update policy](../../docs/UPDATES.md#central-exceptions). Set a version
  threshold only after verifying the fix in the exact source the updater will
  select. For patches with no verified fixed release, record the upstream
  tracking link and the missing condition here.
- When the candidate contains the fix, remove the patch from the build in the
  same change and run the affected workflow checks. Remove unused patch files
  once their provenance is recorded in Git.

## Aquamarine resume crash

- [Patch](aquamarine-dead-framebuffer.patch) and
  [upstream proposal](https://github.com/hyprwm/aquamarine/pull/498).
  [The held desktop package set](../desktop-packages.nix) applies the patch
  because Aquamarine 0.15.1 can dereference an expired scanout framebuffer
  after a DisplayPort mode-setting failure on resume.
- **Patch expiry:** [Aquamarine 0.16.0](https://github.com/hyprwm/aquamarine/blob/v0.16.0/src/backend/drm/impl/Atomic.cpp)
  still lacks the guards. Once a fixed release is verified, wire expiry to the
  Aquamarine version in the selected Hyprland package set. The current updater's
  ordinary package expiry checks stable Nixpkgs and cannot retire this overlay.
- **Hyprland hold:** The hold selects a known-working compositor and plugin
  package set after no-signal logins. Its release needs a successful cold login
  on all three displays. A patch retirement candidate also needs successful
  Hyprland and HyprExpo builds and repeated suspend-to-lock-screen recovery
  with a fallback boot entry available.
