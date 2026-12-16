# Player frame health fade

## Intentions

- Problem: ElvUI's player Fader has a **Health** rule (stay visible below full
  health; on by default for the player frame). ElvUI skips it when `UnitHealth`
  returns a Midnight secret value, so the frame fades out of combat while hurt.
- Outcome: with that rule on, the player frame stays visible until health is full,
  then fades as before. Respects ElvUI's own toggle. On by default (General page).
- Constraints: never read, compare or store secret health; don't change ElvUI
  settings, frame parents, attributes or secure handlers.

## Behavior

A secure post-hook on `ElvUF_Player:SetAlpha` watches ElvUI's fader. When ElvUI sets
an alpha below its visible alpha (fading or faded), the Health rule is on and
`UnitHealth('player')` is secret, the feature sets the alpha again from
`UnitHealthPercent('player', false, curve)`. The step curve returns ElvUI's visible
alpha below 100% and ElvUI's current (fading) alpha at 100%, so the fade animation is
kept. This is the curve pattern ElvUI itself uses for its mana regen spark. ElvUI's
health events re-run the fader, which re-applies the curve. With readable health the
feature does nothing, because ElvUI's rule already works.

While the curve is applied the frame's alpha is secret. ElvUI handles that by writing
plain alphas again; [Hidden cooldown tooltips](../hidden-cooldown-tooltips/README.md)
treats it as hidden, so cooldown tooltips stay suppressed out of combat even while hurt.

## Acceptance (in game)

- Leave combat below full health: the player frame stays until health reaches 100%,
  then fades.
- At full health out of combat it fades as before; hover and combat still show it.
- No Lua errors (BugGrabber) from the toolkit in and out of combat.
