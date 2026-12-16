# Player frame health fade

## Intentions

- Problem: ElvUI's player Fader has a **Health** rule (stay visible below full
  health; on by default for the player frame). ElvUI skips it when `UnitHealth`
  returns a Midnight secret value (also out of combat), so the frame fades while hurt.
- Outcome: with that rule on, the player health bar stays visible until health is
  full; everything else fades exactly as ElvUI decides (animation, portrait, and
  ToxiUI's Cooldown Manager, which it parents to the player frame). On by default
  (Add-on overrides → ElvUI).
- Constraints: never read, compare or store secret health; keep the frame's own alpha
  plain (ElvUI's fade animation and 3D portrait do arithmetic on it); don't change
  ElvUI settings, parents, attributes or secure handlers.

## Behavior

A secure post-hook on `ElvUF_Player:SetAlpha`, plus player `UNIT_HEALTH` /
`UNIT_MAXHEALTH` events (ElvUI does not rewrite the alpha on health changes while
faded), drive one element: `ElvUF_Player.Health`. While ElvUI's alpha is below its
visible alpha, the Health rule is on and health is secret, the bar ignores its parent's
alpha and gets `UnitHealthPercent('player', false, curve)`: a step curve returning the
visible alpha below 100% and ElvUI's current (fading) alpha at 100%. This is the curve
pattern ElvUI uses for its mana regen spark; parent-alpha opt-out is how ElvUI handles
its 3D portrait. When ElvUI shows the frame, health is readable, or the feature is
disabled, the bar's own alpha and parent-alpha setting are restored.

Limits: only the bar (with its backdrop) stays; texts on ElvUI's raised element
parent, the portrait and power follow the frame's fade.

An earlier version put the secret alpha on the whole frame. That broke ElvUI's
smooth fade (its fader skips animation for secret alphas), errored in ElvUI's portrait
alpha hook, and showed attached frames such as the Cooldown Manager.

## Acceptance (in game)

- Leave combat below full health: the health bar stays until 100%, then fades.
- Taking damage out of combat while faded (falling) shows the bar again.
- Mouse-leave and combat-end fades are animated as before; the Cooldown Manager stays
  hidden out of combat.
- No Lua errors (BugSack) from the toolkit or ElvUI's Portrait.lua.
