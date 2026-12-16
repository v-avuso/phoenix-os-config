# Hidden cooldown tooltips

## Intentions

- Problem: Blizzard's Cooldown Manager icons keep showing tooltips on hover while
  they are faded out. ToxiUI's Cooldown Manager fading (on by default) parents the
  viewers to ElvUI's player frame, so they only inherit its alpha and stay mouse-enabled.
- Outcome: hovering an invisible cooldown icon shows no tooltip; visible icons keep
  theirs, and a tooltip still open when the icons fade out disappears with them.
  On by default (Tooltip page).
- Constraints: never Show/Hide, reparent or change mouse handling of the Blizzard
  viewers. ToxiUI documents that touching them from add-on code taints viewer data.

## Behavior

A `GameTooltip` `OnShow` hook checks whether the owner sits inside one of the four
viewers (`EssentialCooldownViewer`, `UtilityCooldownViewer`, `BuffIconCooldownViewer`,
`BuffBarCooldownViewer`). If the owner's effective alpha is at most 0.05 the tooltip is
hidden at once. Otherwise a small watcher hides it if the owner later fades out, and
stops when the tooltip hides or changes owner. Effective alpha covers any fading
source (ToxiUI, ElvUI fader, Edit Mode opacity, per-icon fades), so the feature does
not depend on ToxiUI.

Only Cooldown Manager owners are checked. A generic "invisible owner" rule would break
mouseover-fade frames such as ElvUI's player frame, which are still at alpha 0 when
their tooltip opens and fade in afterwards.

## Acceptance (in game)

- Out of combat with the player frame faded, hovering where cooldown icons sit shows
  no tooltip.
- With the icons visible (combat, or hovering the player frame), tooltips appear.
- Hovering an icon as it fades out removes the tooltip.
- A secret effective alpha (from [Player frame health fade](../player-frame-health-fade/README.md)
  while the player frame is meant to be faded) counts as hidden, so tooltips stay
  suppressed out of combat even while hurt.
