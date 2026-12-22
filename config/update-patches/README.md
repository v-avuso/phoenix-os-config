# Local dependency patches

## Intentions

Keep the complete patch inventory together so a dependency upgrade can locate
each local change, its owner and the evidence needed to remove it. Each commit
listed as provenance can be inspected in this repository with `git show`.

The package subdirectories hold patches applied explicitly by their owning
modules. The [update policy](../../docs/UPDATES.md#central-exceptions) can also
apply a direct child of this directory through `config/updates.json`.
Unattended expiry requires a verified fixed version from the exact selected
source and an explicit `removeAtVersion`. The updater removes a satisfied
policy entry and leaves the patch file for later reviewed cleanup.

## Display and desktop

### Aquamarine

- [aquamarine-dead-framebuffer.patch](../../desktop/hyprland/patches/aquamarine-dead-framebuffer.patch) prevents
  the compositor crashing on an expired scanout framebuffer after a DisplayPort
  mode-setting failure on resume. [The held desktop package set](../../desktop/hyprland/packages.nix)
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

### Caelestia and Thunar

- [caelestia-gtk-thunar.patch](../../desktop/caelestia/patches/caelestia-gtk-thunar.patch)
  makes the CLI generate matching light and dark GTK3 theme names and legible
  Thunar selection colors. [Caelestia's CLI override](../../desktop/caelestia/home.nix)
  appends it to the upstream custom patch phase. Provenance is `eb5f275`.
  Remove once the selected generator sets the correct theme and renders
  focused, unfocused and multiple selections in icon and detailed views.
- [thunar-live-user-css.patch](../../desktop/thunar/patches/thunar-live-user-css.patch) refreshes an
  app-scoped provider when Caelestia writes valid GTK3 CSS and retains the
  last good rules on errors. [The Thunar system module](../../desktop/thunar/default.nix)
  applies it. Provenance is `eb5f275`. Remove when native behavior can switch
  the palette in a running Thunar instance and retain the prior valid rules
  after a bad update. The [Thunar fixture](../../desktop/thunar/tests/thunar.nix)
  exercises both patches.
- [caelestia-idle-command.patch](../../desktop/caelestia/patches/caelestia-idle-command.patch)
  connects manual IPC blanking and automatic idle actions to the
  [blanking overlay](../../desktop/caelestia/idle/README.md).
  [The shell override](../../desktop/caelestia/home.nix) applies it and supplies the
  overlay QML. Provenance is `887d097`. Remove when a supported shell interface
  preserves immediate blanking on every output, explicit restore, the one-second
  input grace period and automatic idle, lock and cursor behavior.
- [caelestia-audio-popout.patch](../../desktop/caelestia/patches/caelestia-audio-popout.patch)
  changes volume when scrolling on the bar's audio icon or anywhere in its
  popout, and makes the popout's "Open settings" start `general.apps.audio`
  (pwvucontrol) instead of Caelestia's audio page; no setting covers either.
  [The shell override](../../desktop/caelestia/home.nix) applies it. Provenance is
  this patch's introducing commit. Remove when upstream offers both. Check by
  scrolling on the icon, the popout's empty area and its slider (one step
  each), on workspaces (still switches), and by pressing the button.
- [caelestia-u2f-lock.patch](../../desktop/caelestia/patches/caelestia-u2f-lock.patch) adds an
  optional user-verified security-key PAM context alongside password unlock.
  [The shell override](../../desktop/caelestia/home.nix) binds the PAM module.
  Provenance is `c87e7dd`. Remove when the supported lock setup offers
  equivalent security-key unlock and allows a password after an absent or
  rejected key. It also replaces a security-key request left over from before
  sleep on resume: that request stayed stuck ~17 s after wake (2026-12-18/19
  journals), delaying the key on the lock screen. Exercise key success, retry,
  failure feedback, password recovery and touch right after resume with the
  physical device. See the [PAM guide](../../modules/security/YUBIKEY_PAM.md).

### Quickshell

- [quickshell-hyprland-stale-workspace.patch](../../desktop/caelestia/patches/quickshell-hyprland-stale-workspace.patch)
  removes a Hyprland toplevel from its previous workspace whenever its
  workspace changes. Upstream only does so for `movewindowv2`; a `j/clients`
  snapshot taken before a move and parsed after it left login windows that
  rules move off workspace 6 listed there for the session. A fullscreen window
  among them hid the Caelestia bar and blocked its drawers on that workspace.
  [Caelestia's shell override](../../desktop/caelestia/home.nix) builds the patched
  Quickshell from the source Caelestia pins. Provenance is the commit that adds
  this entry; upstream `master` still lacks the removal (checked 2026-12-18).
  Remove when the selected Quickshell source removes stale members itself and
  the [membership check](../../desktop/caelestia/tests/quickshell-workspace-membership/run.sh)
  passes against the unpatched build; it fails on the unpatched 0.3.1.

### HyprExpo

[The plugin package](../../desktop/workspaces/overview.nix) selects each patch with
its matching Hyprland ABI. The [workspace guide](../../desktop/workspaces/README.md)
describes the five-preview grid and window drag-and-drop.

- [persistent-previews.patch](../../desktop/workspaces/patches/persistent-previews.patch)
  includes persistent empty workspaces in the Hyprland 0.56.2 build.
  Provenance is `52d6c22`. Retire with that ABI or when native previews
  include those workspaces and window dragging still works.
- [persistent-previews-057.patch](../../desktop/workspaces/patches/persistent-previews-057.patch)
  includes persistent empty workspaces using the regular-workspace type for
  Hyprland 0.57.0. Provenance is `0223c80`. Retire with that ABI or after the
  same preview and drag-and-drop checks pass on a compatible native build.

### Kando

[The Kando package override](../../desktop/kando/home.nix) applies both patches
to the pinned 2.3.0 source. The [packaging fixture](../../desktop/kando/tests/packaging.nix)
checks the exact source and wrapper.

- [shortcut-hold.patch](../../desktop/kando/patches/shortcut-hold.patch) forwards portal shortcut
  lifetime into the pointer and gesture handling so F23/F24 can drive held
  menus. Provenance is `15e8cda`, `cdb3b64` and `a13ac6c`. Remove when
  supported Kando behavior passes physical checks for first 100-pixel
  threshold crossing, center-release cancellation, and ordinary keyboard and
  pointer input.
- [portal-app-id.patch](../../desktop/kando/patches/portal-app-id.patch) registers the packaged app
  ID per D-Bus connection so Kando can open global shortcuts on newer
  portals. Provenance is `9811e96` and
  [upstream PR #1416](https://github.com/kando-menu/kando/pull/1416).
  [Kando 3.0](https://github.com/kando-menu/kando/blob/main/docs/changelog.md#kando-300)
  includes an app-ID fix and changes the config schema. Retire when a selected,
  compatible package with its matching desktop entry starts successfully
  and both shortcuts work through the actual Hyprland portal.

### Hyprland screencopy portal

- [portal-app-id.patch](../../desktop/hue-lighting/patches/portal-app-id.patch)
  forwards the request's app ID to the picker so Hue alone can auto-pick its
  screen by layout and default the restore-token checkbox. [The portal override](../../desktop/hue-lighting/portal.nix)
  applies it to inspected versions 1.4.1 and 1.5.0. Provenance is `1f9f810`
  and `762bd12`. Retire when a supported picker interface provides equivalent
  app identity and the [isolated consent check](../../desktop/hue-lighting/README.md#checks)
  confirms the checkbox defaults only for Hue and unrelated apps still need
  explicit source approval.

## Session restore

- [window-identity-splash-allowlist.patch](../../desktop/hypr-persist/patches/window-identity-splash-allowlist.patch)
  adds two hypr-persist rules. `rules.identity` saves a per-class title token
  and moves restored windows to the workspace saved for it, so several
  windows of one class (Firefox) keep their workspaces. `rules.splash_supersede`
  limits layout restore's splash closing to listed classes, so a second window
  of the same class no longer closes the first. [The hypr-persist module](../../desktop/hypr-persist/home.nix)
  applies it to 0.1.2 (`31836057`). Upstream has neither option. Both parts
  are written to be offered upstream as separate changes. Remove each part when
  the selected upstream source provides equivalent behavior and the
  [session fixture](../../desktop/hypr-persist/tests/hypr-persist.nix) plus a
  reboot with three Firefox windows on separate monitors pass.

## Audio and add-on management

- [psysonic-safe-output.patch](../../modules/services/music/patches/psysonic-safe-output.patch) filters
  ALSA's discard-only null PCM and recovers a missing saved device after
  the system default opens. [The music module](../../modules/services/music/default.nix)
  applies it to Psysonic 1.55.0 at `bd6c320`. Provenance is `14c0285`.
  Remove when the unpatched candidate passes the
  [output regression cases](../../modules/services/music/tests/psysonic-output.py)
  with concurrent settings preserved and audible playback confirmed.
- [instawow-bounded-ranges.patch](../../modules/apps/games/wow/patches/instawow-bounded-ranges.patch)
  avoids full downloads when the GitHub assets API rejects suffix ranges,
  bounds add-on network work and preserves cancellation. [The WoW package
  override](../../modules/apps/games/wow/wow.nix) applies it to InstaWoW
  7.3.0. Provenance is `871b4d38`.
  [Upstream 7.3.1](https://github.com/layday/instawow/blob/v7.3.1/src/instawow/_sources/github.py#L168-L195)
  still uses suffix probes with an unrestricted fallback. Remove when the selected
  source passes the [native regression fixture](../../modules/apps/games/wow/tests/test_instawow_ranges.py)
  and a read-only update dry run against the affected release provider.
- [instawow-warn-only.patch](../../modules/apps/games/wow/patches/instawow-warn-only.patch) lets scheduled
  work warn and continue for explicitly optional add-ons while surfacing
  required add-on failures. [The same package override](../../modules/apps/games/wow/wow.nix)
  applies it. Provenance is `6835dfde`. Remove when supported per-package
  failure policy preserves these outcomes and retries optional packages on
  the next due run, or when that optional-package policy is deliberately retired.

## Hardware and authentication

- [replenish-rx-buffers.patch](../../hardware/wifi/patches/replenish-rx-buffers.patch) replenishes
  reaped ath12k descriptors and releases incomplete buffers after receiving
  no complete packet. [The metal Wi-Fi module](../../hardware/wifi/default.nix)
  applies the experimental backport via `boot.kernelPatches` to held Linux
  7.3.7 for both metal targets. Provenance is `efb2d11` and the
  [kernel submission](https://lists.openwall.net/linux-kernel/2026/10/16/1632).
  Remove once the selected kernel has an equivalent fix or a controlled trial
  shows no benefit for WCN7850 stalls. Evaluate both targets, keep a working
  boot fallback and verify Wi-Fi after a coordinated reboot. See the
  [Wi-Fi guide](../../hardware/wifi/README.md#experimental-receive-buffer-backport).
- [pam-u2f-polkit-retries.patch](../../modules/security/patches/pam-u2f-polkit-retries.patch)
  lets Polkit keep waiting after authenticator action timeouts and offer
  the FIDO2 PIN after three biometric misses, before password fallback.
  [The security module](../../modules/security/default.nix) limits the
  override to Polkit. Provenance is `bb5852c`. Remove when the installed stack
  can provide that Polkit-only behavior through supported configuration.
  Check the [PAM fixture](../../modules/security/tests/pam-desktop-conditional.nix)
  and the retry, PIN, password and Cancel paths in a real Polkit prompt.

## OpenShell shutdown candidates

[The candidate package recipe](../../modules/development/ai/agent/shutdown/packages.nix)
applies all three patches to OpenShell 0.1.2 at `6648bd0` for the
opt-in shutdown ordering feature. Provenance is `08d7c870` and the
[shutdown validation receipts](../../modules/development/ai/agent/tests/shutdown-cancellation/README.md).

- [supervisor.patch](openshell/supervisor.patch) delivers explicit administrative
  cancellation to an attached client with bounded writer drain. This path
  skips the durable report RPC. Remove once a matched upstream supervisor
  delivers the expected terminal cancellation and completes stop within
  the ten-second acceptance limit.
- [runtime-classification.patch](openshell/runtime-classification.patch)
  distinguishes a successful administrative stop from an expired
  recovery failure. Remove once the matched upstream runtime proves both
  outcomes and preserves the original classification across stop retries
  and competing shutdown owners.
- [log-drain.patch](openshell/log-drain.patch) drains the accepted log tail and
  waits for the gateway RPC acknowledgement within a fixed budget. Remove
  once official matched binaries deliver the tail and acknowledgement on
  ordinary and ordered shutdown and handle peer loss with bounded local cleanup
  and an accurate unacknowledged result.

## Source adapters kept with their owners

The patch files above are build inputs. Executable source transformations keep
their fixtures and runtime contracts with their modules. Examples include the
[Codex Desktop bundle adapters](../../modules/development/ai/agent/gui.nix)
and [OPie staging](../../modules/apps/games/wow/AddOns/PhoenixWoWToolkit/features/opie-center-release/README.md).
The [ToxiUI Damage Meter adapter](../../modules/apps/games/wow/patchers/toxiui-damage-meter.py)
skips Blizzard's secret `specIconID` values that made ToxiUI 7.6.4 raise on every
meter refresh after WoW 12.1.x. It becomes a no-op once the installed skin carries
upstream commit `56d76867` (`GetPlayerSpecID`); remove its wiring, script and
test after that release is installed.
The [WorldQuestTracker race minimap adapter](../../modules/apps/games/wow/patchers/worldquesttracker-race-minimap.py)
makes v12.1.7.562's skyriding race minimap start only for quests with race data;
tracking an ordinary quest during a race otherwise raised an error every frame until
a reload. It becomes a no-op once upstream checks the quest before replacing the
race; remove its wiring, script and test then.
Build-time substitutions for installed paths, desktop entries and generated
configuration likewise live in their package recipes.
