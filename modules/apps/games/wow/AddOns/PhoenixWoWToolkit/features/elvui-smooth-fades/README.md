# ElvUI smooth fades

## Intentions

- Problem: ElvUI runs all its fades (unit frame fader, mouseover bars and others)
  from one private manager frame that steps only every 0.05 s, so fades look choppy
  (about 20 fps). This is ElvUI's design, not a setting.
- Outcome: fades animate every rendered frame with unchanged durations. On by
  default (Add-on overrides → ElvUI).
- Constraints: no ElvUI file edits or copied code; leave ElvUI untouched if its
  internals no longer match.

## Behavior

The manager frame is a local in ElvUI's `Animation.lua` and has an OnUpdate only while
a fade runs. A post-hook on `E:UIFrameFade` searches once, at the first fade, for the
frame whose OnUpdate is `E.UIFrameFade_OnUpdate` and that has a numeric `delay`, then
sets `delay` to 0. ElvUI's step adds the real frame time plus the delay, so durations
stay the same. Disabling restores the original delay. If no such frame is found,
nothing changes. Cost: fading frames update every frame instead of 20 times a second.

## Acceptance (in game)

- Mouse-leave and combat-end fades of the player frame look smooth.
