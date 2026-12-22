# Fixes applied to installed add-ons

The [ToxiUI Damage Meter adapter](toxiui-damage-meter.py)
skips Blizzard's secret `specIconID` values that made ToxiUI 7.6.4 raise on every
meter refresh after WoW 12.1.x. It becomes a no-op once the installed skin carries
upstream commit `56d76867` (`GetPlayerSpecID`); remove its wiring, script and
test after that release is installed.

The [WorldQuestTracker race minimap adapter](worldquesttracker-race-minimap.py)
makes v12.1.7.562's skyriding race minimap start only for quests with race data;
tracking an ordinary quest during a race otherwise raised an error every frame until
a reload. It becomes a no-op once upstream checks the quest before replacing the
race; remove its wiring, script and test then.
