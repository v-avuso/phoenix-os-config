# Hue edge lighting

## Intentions

- Synchronize the selected source's narrow left/right edges to the corresponding
  lamps, with one on/off control and one linked glow adjustment.
- Start without questions on usual layouts by auto-picking the screen, and keep
  the full native picker available for any other choice, remembered across starts.
- Keep Huenicorn unpatched, credentials/profile state private and writable, and
  control traffic on localhost. Start the panel with the graphical session;
  screen capture and light streaming remain explicitly enabled on demand.

## Use

Launch **Hue Sync** from the application menu, or `phoenix-hue-control`.
The panel starts at login as the user service `phoenix-hue-control.service`, tied
to `hyprland-session.target`; it opens no browser automatically. The launcher starts
or reuses that service and opens <http://127.0.0.1:8217>. Sync starts off. Enable **Sync**. Without a remembered
source, Hue picks the screen by Hyprland layout (sorted by x): one monitor uses
it, three use the middle one. Two monitors cannot be spanned by one portal stream,
so two, four or more show the system picker. Auto-picks are not remembered, so
each start follows the current layout. In the picker, **Allow a restore token** is
checked by default for Hue; leave it checked to remember the source. Later starts
reuse the saved choice while the portal considers it valid. Disconnected/changed
displays or revoked permissions may require a new selection.

**Source…**, first in the small action row at the bottom of the card, stops the owned capture, forgets only its saved source token, and opens the
full Screen/Window/Region picker again instead of auto-picking. The replacement
is remembered by the same native flow and stays until the next **Source…** choice. **Huenicorn ↗** and **Edge test ↗** follow it. No monitor connector is hardcoded.
A direct dropdown is omitted because Huenicorn exposes no monitor-list/switch API.

Disable **Sync** to stop the owned process and release Entertainment streaming.
This does not promise to turn lamps off or restore a scene. Closing the browser
tab leaves the panel/sync running; reopening the launcher returns to it.
Stopping `phoenix-hue-control.service` stops its owned capture child. Logging out
stops the panel; the next login starts it with Sync off. Inspect startup failures
with `journalctl --user -u phoenix-hue-control.service`; the capture log keeps
only the latest run.

Each start first checks that the paired bridge answers at Huenicorn's
`bridgeAddress`. If it moved (new router, lease or subnet), the controller scans
directly connected IPv4 networks no wider than /22, updates only `bridgeAddress`
and records the bridge ID in its state directory. The paired username is sent
only to that recorded bridge, or before one is recorded, to devices answering as
a Hue bridge. If none is found, Sync reports it instead of starting. A DHCP
reservation for the bridge avoids the scan.

**Brightness** links gamma correction across every active channel in the selected
Entertainment profile through Huenicorn's API. While dragging it applies at most
about ten updates per second (latest value wins, no profile save); release saves
the final value. **0%** is neutral,
negative values darken and positive values brighten. **100%** sends maximum
streamed brightness for every non-black sample; black remains black. This is a
boost setting, not a lamp-output percentage at intermediate positions. Saturated
colors still have their own physical light output; an image whose sampled edge
averages to black stays dark. High boost flattens brightness differences.

Neutral remains at 25% of the slider: dimming occupies the first quarter and
brightening the remaining three quarters. Saved profiles are preserved: the old
native maximum `gammaFactor=1` now displays **75%**, with identical light output
until adjusted. The original native slider's range was not the API's limit.
The adapter maps positive boost `b` to `gammaFactor=-log2(1-b)/2`, so the native
brightness exponent is `1-b`. At 100%, finite gamma 16 makes every positive
32-bit float brightness round to 1 while keeping `0 ** exponent = 0`. This uses
the existing API without patching the capture engine. Dimming retains native
factors -1 to 0. The six gradient channels still follow their configured edges;
they do not become six separate sampling zones. Avoid editing channel gamma in
the native setup page simultaneously; its slider only presents the older range.

## Private setup

Huenicorn reads `~/.config/huenicorn/config.json` and its named profile. These
contain keys and bridge-specific state: never declare them as Nix files or commit
them. The controller requires an existing paired config, `boundBackendIP` set to
`127.0.0.1`, and `restServerPort` set to `8215`. Keep the directory mode `700`,
files `600`. Pairing and initial screen/area setup use upstream's local interface;
never launch its default all-interface server without a localhost config first.

The trial uses the separate **Linux edge trial** Entertainment area, with three
independent segments per lamp. Left channels use `(0,0)`–`(0.08,1)`; right channels
use `(0.92,0)`–`(1,1)`. Profile membership and IDs remain private runtime state.
At 3840×2160, native `subsampleWidth=3840` avoids downscaling across strip
boundaries; fractional pixel endpoints are rounded by upstream. `refreshRate=25`
sets the requested rate, not a measured delivery guarantee. Capture permission
uses the native portal approval and restore-token flow. Builds and isolated portal
checks do not establish saved-source restoration on the shared desktop.
The launcher limits OpenCV/OpenBLAS/OpenMP worker counts to one per library.
An initial 10-second native-resolution trial used 573% CPU; the combined limits
reduced a later sample to 42.6% (one CPU core = 100%), about 227 MiB RSS. These
samples are not a controlled game-performance comparison. User tests confirmed
independent whole-lamp response, interior exclusion, and fullscreen gameplay.
The operator also confirmed manual all-screen blank/return recovery without a
restart. Automatic idle blanking, video-only coverage and delivered FPS remain
unverified; do not infer them from a successful build or handshake.

## Ownership and decisions

- `package.nix` packages upstream Huenicorn 1.2.0 at an exact revision without
  patches, following its official flake recipe with Phoenix's locked package set.
  Upstream needs httplib 0.46 while Phoenix supplies 0.30, so only this dependency
  is pinned separately. Network dependency fetching during compilation is disabled.
- `bridge.py` checks and rediscovers the paired bridge on connected networks.
- `control.py` owns one child process and a loopback HTTP API. Exact Host/Origin
  checks protect panel mutations; no shell commands or caller-selected executables
  are accepted over HTTP. Logs go to `~/.local/state/phoenix-hue-control/` with
  restrictive permissions. It never signals arbitrary/external Huenicorn instances.
- `panel.html` presents sync, screen selection and glow controls. Slider drags post
  `live: true` (apply without `saveProfile`); release saves. Rarely needed notes sit
  behind small hover/focus info tips, and a spinner marks starting/stopping. The native UI remains available for setup while sync is running; `edge-test.html`
  supplies the isolated red/blue test from the same panel server.
- `sources.py` owns the auto-pick layout rule and the remember-checkbox default.
  `portal-picker.py` answers Hue's requests with that pick, or executes the
  original native picker with other applications' args unchanged.
- `home.nix` supplies the login-owned panel service, launcher, desktop entry and custom-picker
  wiring. The metal host selects the portal from `portal.nix`, which applies the
  [caller identity patch](../../config/update-patches/README.md#hyprland-screencopy-portal).

Lumux's Entertainment path mixes top/bottom zones into lamp outputs. Lumen's
normal settings sample wider strips. Huenicorn's native rectangles passed the
strict isolation trial, but it lacks master brightness. A small API/process adapter
retains that proven capture path without a fork; linked gamma is an explicitly
accepted approximation. HyperHDR was inspected as a fallback with native luminance
adjustment; it has not been installed or runtime-validated here.

On Wayland, Huenicorn 1.2.0 delegates source selection to the portal and exposes
no monitor-list/switch API. A custom picker alone cannot identify its caller in
Hyprland portal 1.4.1 or 1.5.0. The small patch passes the existing request app ID
through as `XDPH_APP_ID`. Huenicorn runs in a fresh on-demand
`app-org.phoenix.HueSync-RANDOM.scope`, following the [desktop application unit
convention](https://systemd.io/DESKTOP_ENVIRONMENTS/); the [portal frontend's native
host-app detection](https://github.com/flatpak/xdg-desktop-portal/blob/1.22.1/src/xdp-app-info-host.c)
extracts that identity. Since 1.21 it does so only when a desktop file with that
ID exists, so the launcher entry is named `org.phoenix.HueSync.desktop`. `systemd-run --scope` executes the workload in the owned
child process, preserving the controller's stop semantics. The capture engine
still starts on demand; only the panel runs as a login service, with no engine fork.

Application IDs are forgeable, not authentication. Auto-pick (an operator
decision) therefore also requires a one-shot grant that the controller writes to
its private state directory just before its own start. It names the exact scope
unit, expires after 30 seconds and is consumed by the first picker request. The
picker also requires that scope to be the only active Hue scope, so a second
process claiming Hue's ID falls back to the dialog. Residual risk: a same-user
process that can write the controller's state directory, or attach itself to
Hue's scope during that window, could capture that one screen silently. Hyprland
does not enforce its screencopy permissions here, so native Wayland clients can
already capture without a dialog; sandboxed processes that only reach the screen
through the portal keep the dialog unless they reach those paths. Auto-pick stays
limited to Hue, whole outputs and no restore token. **Source…** writes a manual
grant instead. Other applications always get the native picker with their
original arguments.
The native portal validates token restoration and Huenicorn saves replacement
tokens in its private config. Normal starts never remove them. Revisit the small
patch on portal upgrades; its reviewed-version allowlist is deliberate. Its narrow
patch hunks preserve 1.5.0's custom-picker environment and source-selection changes.

The upstream web UI has no authentication and bridge HTTPS verification is disabled
upstream. Loopback binding prevents LAN exposure, not control by other local
processes. The panel is not intended for remote access or reverse-proxy deployment.

## Brightness ceiling (investigated 2026-12-16)

Sync at 100% looks much dimmer than the same lamps at full white from the Hue app.
This is the known entertainment-mode ceiling, not a Phoenix limit:

- At 100% every channel streams white (x 0.323, y 0.329) at the maximum 16-bit
  brightness (65535). Verified in Huenicorn `Runtime.cpp` and `Streamer.cpp` and in
  the live channel `gammaFactor` (16).
- The Hue app's Brightness balancer for the entertainment area was already at max.
- An RGB-mode stream trial (white as full RGB) was not brighter, possibly slightly
  dimmer, and was reverted.
- Hue Sync desktop 1.3 (9 Aug 2019) added brightness "past 100%" without a
  public mechanism. The entertainment developer docs require a login.

Recheck only with new evidence: entertainment API v2 changes or new stream fields,
bridge or lamp firmware notes on entertainment brightness, an official explanation
of Hue Sync's boost, or open-source streamers (HyperHDR, diyHue) reporting brighter
output. Compare against a white test with Sync on and off.

## Checks

```sh
python3 -B -m unittest discover -s desktop/hue-lighting -p 'test_*.py'
node desktop/hue-lighting/test_panel.mjs
```

Tests exercise linked updates/save, input bounds, owned-child stopping, unsafe
binding rejection, token preservation and explicit reset, native picker routing, auto-pick layout and grant checks,
slider mapping and cross-origin/rebinding rejection with a disposable local server.

`tests/portal-runtime.py` uses a private session bus and disposable configuration.
Its native-picker stand-in records arguments and declines selection. The private
runtime has no Hyprland socket, so Hue's auto-pick falls back to the picker. Both
Hue and an unrelated app must fail capture; only Hue receives the remember flag.
It never changes live desktop services, Huenicorn state or lamps:

```sh
python3 -B desktop/hue-lighting/tests/portal-runtime.py \
  --portal "$portal_package" --frontend "$portal_frontend" \
  --picker-config "$picker_config" --probe-python "$gio_python"
```

After deployment, with no remembered source and three monitors, enable sync and
confirm the middle screen starts without a picker. Change **Source…**, select a
replacement and repeat. Confirm the checkbox can still be unchecked and other
applications retain their native picker. These are operator desktop acceptance
checks, separate from build/isolated fixture results.

Home Manager owns the launcher/desktop entry. Apply the new portal package and
configuration through its normal desktop service lifecycle. Existing captures
belong to the portal instance that created them; refreshing the panel alone does
not replace it. Never restart shared capture services merely for validation.
