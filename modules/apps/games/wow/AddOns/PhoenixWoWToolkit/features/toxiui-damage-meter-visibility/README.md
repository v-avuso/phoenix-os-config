# ToxiUI damage meter visibility

## Intentions

- Problem: ElvUI_ToxiUI 7.6.4's Damage Meter skin (`Modules/Skins/DamageMeter.lua`) turns
  Blizzard's `damageMeterEnabled` setting back on and shows the meter whenever
  `Blizzard_DamageMeter` loads, so unticking **Enable damage meter** lasts only until the
  next reload or login. A skin should restyle the meter, not decide whether it shows.
- Outcome: Blizzard's setting alone decides visibility; ToxiUI still skins the meter when it
  is on. On by default (Add-on overrides → ToxiUI).
- Constraints: no ToxiUI edits or copied code. Restoring the player's own per-character
  setting is not a cosmetic CVar change.

## Behavior

ToxiUI makes the write through ElvUI's public `E:SetCVar`, and only when the setting was
off; nothing else calls it for this setting. A post-hook treats the first such enabling
write of the session as ToxiUI's and sets the value back to `0` on the next frame, after
ToxiUI's own `DamageMeter:Show()`. Blizzard's setting callback then hides the meter. Later
writes, and the player's changes through Blizzard Settings or DamageMeterKeybind (plain
`SetCVar`), are left alone. The meter may exist for one frame during loading.
Disabling the checkbox leaves ToxiUI's behavior unchanged from the next load.

Upstream: worth reporting to ToxiUI; the fix there is to drop the force-enable block.

## Acceptance (in game)

- Untick **Enable damage meter**, `/reload`: the meter stays hidden and unticked.
- Tick it again, `/reload`: the meter shows with the ToxiUI skin.
