# Local patches

- [aquamarine-dead-framebuffer.patch](aquamarine-dead-framebuffer.patch) prevents
  the compositor crashing on an expired scanout framebuffer after a DisplayPort
  mode-setting failure on resume. [The held desktop package set](../packages.nix)
  applies it to Aquamarine 0.15.1. Provenance is `0b7f797` and
  [upstream PR #498](https://github.com/hyprwm/aquamarine/pull/498), which closed
  without merging. [Issue #466](https://github.com/hyprwm/aquamarine/issues/466)
  tracks the defect. [Aquamarine 0.16.0](https://github.com/hyprwm/aquamarine/blob/v0.16.0/src/backend/drm/impl/Atomic.cpp)
  still lacks the guards.

Remove it when the exact Aquamarine source selected by the Hyprland package set
has an equivalent fix and Hyprland and HyprExpo build and repeatedly resume to
the lock screen with a fallback boot entry available. Once a fixed release is
verified, tie expiry to Aquamarine in that package set. The ordinary updater
looks up package patches in stable Nixpkgs. The separate Hyprland hold addresses
no-signal logins and requires a successful cold login on all three displays.
