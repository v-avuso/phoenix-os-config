# Phoenix quality-of-life add-on for World of Warcraft

Small improvements that you switch on one by one. No setup, one settings page, and each
feature works without the others. In the game it is called **Phoenix WoW Toolkit**.

- **Items:** the bank finds the right tab by itself; tooltips compare compactly and show
  a 3D preview.
- **Combat:** aura bars and damage-over-time borders for the spells you choose.
- **Interface:** turn the camera across unit frames, smoother fades, a quieter objective
  tracker.
- **Repairs for other add-ons:** ElvUI, ToxiUI, OPie and WoW-Pro, used only if installed.

**Status:** experimental. I made this for my own game and share it because it may help
others. Expect rough edges and changes. Many features still wait for a full test in the
game; the [list](#features) says which. Developed inside
[Phoenix](https://github.com/v-avuso/phoenix-os-config); report issues and suggest
changes there.

## Intentions

Small independently configurable features share initialization, account-wide
preferences and one native Settings page. Keep implementation, research, tests and
manual acceptance with their feature.
Preserve other add-ons, user profiles, bindings and secure input authority.

Optional integrations should keep working through dependency updates whenever the
capabilities they use still work. If an integration cannot initialize or render
safely, preserve the native UI and unrelated features, restore any Toolkit-owned
changes, and make the failure diagnosable. Document any exact version requirement
with the compatibility or safety constraint that requires it.

## Install and use

Download this repository into `World of Warcraft/_retail_/Interface/AddOns/` and name the
folder exactly `PhoenixWoWToolkit`. Restart the game. `/pwt` opens
**Options → AddOns → Phoenix WoW Toolkit**. **Tooltip** contains appearance, preview
and comparison options; **Combat** contains configurable combat indicators and
class/spec presets; **Add-on overrides** has one sub-tab per changed add-on (Blizzard
UI, ElvUI, OPie, WoW-Pro) with a checkbox per feature, so each change's scope is visible. Preferences live in WoW-owned
`PhoenixWoWToolkitDB.features.<id>`; removing the add-on does not delete them.

Retail loads the Retail features listed below. Forever loads the objective tracker,
tooltip features, experimental Combat Tracking and the opt-in ElvUI hold-to-cast
feature. Combat Tracking and OPie Visual Delay default off in Forever. Combat probes
for the native AuraSlot API; its Retail Druid presets and live behavior are not
verified there. OPie is pinned to version 8.10.2 and the checked client interfaces.
Empty pages say that no options are available.
Forever behavior still requires in-game acceptance.

## Features

- [WoW-Pro button bar](features/wowpro-button-bar/README.md): respect WoW-Pro's hidden-bar preference after initialization.

- [Smart bank deposit](features/bank-deposit/README.md): right-click sends a bag item to the bank tab that already holds it, else to the open tab; in-game acceptance remains.

- [ElvUI hold-to-cast](features/elvui-hold-to-cast/README.md): opt-in Forever binding adapter for supported ElvUI bars; in-game acceptance remains.

- [Objective Tracker](features/objective-tracker/README.md): hide the global header and independently make section buttons invisible but clickable.

- [OPie Visual Delay](features/opie-visual-delay/README.md): experimental version-pinned visual delay, without intentional action latency. Local proof passes; client/combat acceptance remains.
- [OPie hidden quick actions](features/opie-center-release/README.md): opt-in slices with `hide-active`, using a private local OPie adapter.

- [Hidden cooldown tooltips](features/hidden-cooldown-tooltips/README.md): no tooltips from faded-out Cooldown Manager icons; in-game acceptance remains.

- [Unit frame camera drag](features/unit-frame-camera-drag/README.md): right-drag over a unit frame turns the camera, a plain right-click still opens the menu; in-game acceptance remains.

- [Player frame health fade](features/player-frame-health-fade/README.md): keep ElvUI's player health bar visible until health is full despite secret health values; in-game acceptance remains.

- [ElvUI smooth fades](features/elvui-smooth-fades/README.md): animate ElvUI fades every frame instead of about 20 fps; in-game acceptance remains.
- [ToxiUI damage meter visibility](features/toxiui-damage-meter-visibility/README.md): keep Blizzard's damage meter off when the player disabled it, although ToxiUI's skin turns it back on at load; in-game acceptance remains.

- [Item Tooltips](features/universal-item-tooltips/README.md): choose the current UI with compact replacement deltas or Dialogue UI's actual renderer and overlapping 3D preview; preserves item information and annotations.

- [Comparison Cleanup](features/comparison-cleanup/README.md): independently hide the verified native equipped-item stat footer, with conservative fallbacks.

- [Combat Tracking](features/combat-tracking/README.md): configurable priority aura bars and combined DoT borders for any class, with Druid presets and ElvUI movers; client/combat acceptance remains.

## Architecture and extension

- `Core.lua`: versioned feature registration, saved preferences, lifecycle, dependency
  refresh and `/pwt`. A feature that fails is reported once, undone and stopped until the
  next reload; the others and the settings page, which names the error, keep working.
- `Options.lua`: a scrollable native Settings canvas with Tooltip, Combat and Add-on overrides
  tabs. Features may set `optionsTab` (`Tooltip`, `Combat`, `Overrides`); omitted, unknown,
  `General` and `Extensions` use Add-on overrides, where `overrides` (else the section)
  names the sub-tab of the changed add-on. A page omits a heading equal to its sub-tab.
  Each section has one heading; contributors on the same page share named sections. Checkbox descriptions use a
  smaller indented font beneath their labels. Compatibility/implementation essays
  belong in module docs, not in the player's settings flow.
- `features/<name>/`: the complete feature, including `Feature.lua`, helpers, README
  and `tests/`. List runtime Lua files in deterministic order in the TOC. Test files
  are never loaded by WoW. Tests requiring upstream code receive an explicit source path.
- `PhoenixWoWToolkit_Camelot.toc`: Forever's separate client manifest. Add only
  features verified for Forever; shared features may appear in both manifests.
- `tests/`: core tests and the standalone runner, independent of PhoenixOS tooling.

The bundle remains one physical add-on: this preserves the working SavedVariables
and install contract. Separate physical add-ons add TOCs, packaging and load-order
contracts without improving current behavior. Extraction later needs a small bootstrap
and a TOC dependency on the core, rather than a new settings framework.

The public registration object is `PhoenixWoWToolkit`, `apiVersion = 1`. An external
add-on declares `## Dependencies: PhoenixWoWToolkit`, checks the API version and calls
`PhoenixWoWToolkit:RegisterFeature(feature)` even after core initialization. Feature
IDs must be unique. A registration provides:

```lua
local Toolkit = PhoenixWoWToolkit
Toolkit:RegisterFeature({
    id = "uniqueFeature", section = "My feature",
    defaults = { enabled = true },
    requires = {{"OtherAddOn", "Its name"}}, -- Optional: off and greyed out while not loaded.
    dependencies = {}, -- Optional add-ons it can use: reevaluates when one loads.
    GetAvailability = function(self) return true end,
    Enable = function(self) -- Start reversible behavior; self.settings is initialized.
    end,
    Disable = function(self) -- Restore only owned changes; gate permanent hooks.
    end,
    RegisterSettings = function(self, panel, y)
        self.checkbox = Toolkit.Options.Checkbox(panel, "Enable my feature", y,
            self.settings, "enabled", function() Toolkit:RefreshFeatures() end,
            "A short player-facing description.")
        return y - 64
    end,
    RefreshSettings = function(self) self.checkbox:SetChecked(self.settings.enabled) end,
})
```

A feature that cannot work without another add-on names it in `requires`. Its settings are
then greyed out, a hover says which add-on is missing, and the saved choice applies again
once the add-on is there. For a single choice use `Toolkit.Options.Block` or `Radio`.

Keep dependencies and capability detection within the feature; `dependencies` merely
requests reevaluation when a named add-on loads. Preserve existing IDs/default keys
when moving files. Late registrations rebuild the canvas on its next refresh.
Independent distribution still requires choosing whether the core owns preferences
or the extracted add-on migrates them; no speculative migration system is included.

## Licence

[MIT](LICENSE): free to use, change and share, without any warranty. The hold-to-cast
feature is adapted from ElvUI HoldToCastFix and keeps
[its own MIT notice](features/elvui-hold-to-cast/LICENSE). The add-ons it works with are not
included and keep their own licences; `stage-opie.py` quotes a few short lines of OPie only
to find the places it changes in your local copy. Not affiliated with Blizzard
Entertainment.

## Validation

```sh
python3 tests/run.py --lua /path/to/lua
# Optional local upstream sources, never downloaded by the tests:
python3 tests/run.py --lua /path/to/lua --opie /path/to/AddOns/OPie
```

Mocks check contracts, not WoW's GPU rendering, protected execution or taint. Each
feature's README owns its in-game acceptance checklist. Run those after approved
installation; never treat a passing local test as combat or desktop acceptance.
