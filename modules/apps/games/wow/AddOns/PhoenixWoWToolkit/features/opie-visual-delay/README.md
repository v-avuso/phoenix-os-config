# OPie Visual Delay

## What it is for

One button does two things. A quick click should only run its action, without the ring
flickering up. Holding the button should show the ring almost at once. The delay is the
balance between both: long enough to outlast a quick click, short enough not to be felt
when holding. The right values are personal; the defaults of 50 ms delay and 100 ms fade-in
are a start. Players tune them finely, so never change saved values.

## Intentions and status

Delay only OPie's visuals, leaving bindings, cursor selection, quick actions and
secure execution with OPie. This version uses narrowly scoped internal post-hooks
explicitly authorized by the operator. It needs no wrapper or OPie source patch.

**Experimental; client acceptance remains required.** The local proof runs OPie's real
renderer and notification Lua with simulated WoW APIs. Actual displayed frames,
protected actions and combat taint remain in-game acceptance; do not call them proven.

The Settings section contains only controls. `enabled`, integer `delayMs` and integer `fadeMs` live
under `PhoenixWoWToolkitDB.features.opieVisualDelay`. Fresh defaults are on / 50 ms delay / 100 ms fade-in;
a previously saved disabled preference from the old placeholder remains disabled.
The slider and numeric field accept 0–1000 ms in 1 ms increments. Enter/focus loss
commits numeric input; Escape restores the saved value. Zero delay means immediate display, including bypassing the fade. Zero fade duration
disables fading. Fade duration has its own slider and exact numeric field.
Changing the delay while waiting uses the original opening time. Enabling while a
ring is already visible takes effect on its next opening, without hiding it mid-use.

## What it relies on

OPie updates by itself, so the feature checks these parts at each start instead of OPie's
version or the game's. If one is missing or found twice, it adds no hooks, OPie shows its
ring normally, and the reason appears in the settings and once per login in the chat.
Read from OPie 8.10.4 and 8.10.6; paths are relative to `AddOns/OPie`.

| Part | How it is recognized and used |
|---|---|
| Notification frame, `OPieCore.lua` | The only frame with the methods `NotifyState` and `BadLizardError`. In 8.10.4 it was the protected ring button, in 8.10.6 it is a hidden frame without a name. OPie's secure code calls `NotifyState` with `open`, `switch` or `close`. `hooksecurefunc` observes it **after** the original; no click, binding, secure snippet or protected attribute is replaced. |
| Ring center, `UI/RingView.lua` | The only ordinary child of `UIParent` that draws `gfx/pointer`, matched by path or file ID, skipping secret values. Size and layer do not matter. |
| `OPieVisualElementsProxy`, `UI/RingView.lua` | The named second root with slices and ghosts. |
| Tooltip, `OPie.HUM.NotGameTooltip` | Hidden with the ring only while it belongs to the proxy. |

`RingView.lua` writes alpha repeatedly during its own animation. Post-hooks record that
intended alpha and reassert zero while the ring is held back; updates of position, scale,
cooldown and selection keep running. `Show` finishes before the notification observer.
`Hide` starts a closing animation, so the logical `close` is observed instead of OnHide.

`Renderer.lua` owns discovery, alpha gating and timer cancellation; `Feature.lua` owns feature registration and settings. No OPie source is
copied or redistributed. Its all-rights-reserved license remains intact.
[Author release notes](https://www.townlong-yak.com/addons/opie/release/8.10)
identify this version and appearance compatibility changes.

## Lifecycle and limits

An `open` notification starts a visual gate after original rendering setup finishes
and before the Lua event returns. `C_Timer.After` starts the reveal. An owned frame runs `OnUpdate` only during the
fade, multiplying the latest native alpha by a linear 0–1 factor. OPie's own
animation remains active. Closing stops the fade and freezes that factor through
the native close animation; it cannot complete an abandoned reveal.
Each opening/settings transition changes a serial, invalidating old callbacks.
A `close` cancels reveal and keeps a still-hidden ring suppressed throughout native
fade-out. Nested `switch` notifications preserve the first deadline or already-visible
state. Disable restores recorded native alpha and cancels pending callbacks and fades.
Changing settings during a fade completes that fade immediately; changing the
delay while waiting still uses the original opening time.

Only alpha on verified ordinary visual frames is changed. No Hide, SetParent,
SetScript on OPie frames, WrapScript, secure-action override, input timer or error-catching fallback
is used by the adapter. `hooksecurefunc` retains the original callback; its observer
is not a new source of protected execution authority. Missing notification methods,
ambiguous discovery or protected visuals leave the feature unavailable. Unexpected client
errors are allowed to surface rather than being swallowed.

There is still runtime risk in an internal integration. The checks are
not proof of compatibility with another
add-on wrapping those methods. The default Mirage skin is the inspected case;
custom skins rendering outside these roots or ignoring parent alpha are unverified.
First-frame suppression depends on normal WoW frame presentation after synchronous
Lua execution. Timers and screen presentation are frame-rate limited: 1 ms settings
precision does not promise 1 ms display accuracy. An added observer takes execution
time, but introduces no intentional wait in OPie's action path.

They notice a removed or doubled part, not a changed meaning: if OPie drew the ring
somewhere else or stopped reporting `open`, the ring would appear without a delay and
without a notice. It can't stay hidden, because a timer reveals it after every `open`.

When it switches itself off after an update, read the new source, adjust the recognition of
that part, and repeat the proof with the old and the new release. Prefer an upstream
visual-only setting if one becomes available. Do not broaden matches or intercept secure
input to make a failed check pass.

## Local proof and in-game acceptance

Run with a separately installed OPie tree; its original code is read, not modified:

```sh
lua features/opie-visual-delay/tests/test.lua . \
  '/path/to/_retail_/Interface/AddOns/OPie'
```

Adding `baseline` as the third argument deliberately fails `ring leaked`, showing
that native OPie immediately makes its visual alpha nonzero. With hooks, the proof
passes taps, cursor/modifier changes during hidden updates, holds, repeated/reopened
menus, nested switches, animation-on/off, tooltip ownership, cancellation, restoration,
zero/max delay, partial/completed/cancelled fades, controls, numeric validation, the login
notice and changed, missing or duplicate parts. It executes unmodified `RingView.lua` and extracts the exact
`NotifyState` callback into an isolated local environment. Frame APIs, protected
snippets and actual casting are not executed in a WoW client.

After separately approved deployment, use a harmless test ring and compare with
**Enable visual delay** off, then on at 50 ms:

1. Tap below 50 ms; compare the normal quick action and verify no opening or closing
   flash. Hold beyond 50 ms, then release with a selected slice.
2. Flick in several directions before reveal; verify the same action as baseline.
   Repeat rapid taps, cancel with Escape/right-click and reopen during fade-out.
3. Use different rings, modifier bindings and nested/embedded/jump rings, including
   transitions while hidden and after reveal. Check ghosts, tooltips and native
   animations on/off, as well as low frame rates.
4. Repeat inside combat with combat-usable actions. Inspect BugSack and protected
   action/taint reporting. Stop on any missed/delayed action, forbidden call or flash;
   the local proof cannot pass this acceptance item.
5. Disable during a pending reveal and after reveal. Check native visuals and ordinary
   tooltips return. Test 0, 1, 50, 250 and 1000 ms, numeric entry/Escape, `/reload` and restart
   persistence. Test fade durations 0, 100 and 1000 ms; close during the fade,
   reopen rapidly and disable mid-fade. Confirm Objective Tracker preferences still work independently.
