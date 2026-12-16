# Player frame health fade

## Intentions

- Problem: ElvUI's player Fader has a **Health** rule (stay visible below full
  health; on by default for the player frame). ElvUI skips it when `UnitHealth`
  returns a Midnight secret value, so the frame fades out of combat while hurt.
- Outcome: with that rule on, the player frame stays visible until health is full,
  then fades as before. Frames attached to it keep their own fade: ToxiUI parents
  Blizzard's Cooldown Manager to the player frame, and it stays hidden while hurt. Respects ElvUI's own toggle. On by default (General page).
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

Cooldown Manager viewers parented to the player frame get the inverse curve on their
own alpha (faded × own opacity ÷ visible while hurt, their own opacity at full health),
so their effective alpha equals what ElvUI's fade alone would give. Their plain
opacity is remembered, followed when Blizzard writes a new one, and restored as soon
as ElvUI shows the frame or the feature is disabled.

While the curves are applied these alphas are secret. ElvUI handles that by writing
plain alphas again; [Hidden cooldown tooltips](../hidden-cooldown-tooltips/README.md)
treats a secret alpha as hidden, which matches the compensated viewers.

## Acceptance (in game)

- Leave combat below full health: the player frame stays until health reaches 100%,
  then fades.
- The Cooldown Manager stays hidden out of combat while hurt, with no tooltips.
- At full health out of combat it fades as before; hover and combat still show it.
- No Lua errors (BugGrabber) from the toolkit in and out of combat.
