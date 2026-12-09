# Temporary dependency patches

## Intentions

Keep local fixes only while the selected dependency needs them.

- When adding a patch, record the failure it addresses, its upstream reference
  when available, where it is applied, and the evidence required to remove it.
- When changing a patched dependency or its package-set pin, check the exact
  candidate source for the fix. Use the [update policy](../../docs/UPDATES.md#central-exceptions)
  expiry mechanism where supported and only with a verified release threshold.
- When the candidate contains the fix, remove the patch from the build in the
  same change and run the affected workflow checks. Remove unused patch files
  once their provenance is recorded in Git.

## Aquamarine resume crash

- [Patch](aquamarine-dead-framebuffer.patch) and
  [upstream proposal](https://github.com/hyprwm/aquamarine/pull/498).
  [The held desktop package set](../desktop-packages.nix) applies the patch
  because Aquamarine 0.15.1 can dereference an expired scanout framebuffer
  after a DisplayPort mode-setting failure on resume.
- Remove it when the exact Aquamarine source selected by the desktop package set
  contains equivalent protection for expired framebuffers during connector
  restoration and plane setup. Verify the unpatched candidate builds with
  Hyprland and HyprExpo, then boot it with a fallback available and check
  that all three monitors return to the existing lock screen across repeated
  suspend/resume cycles.
