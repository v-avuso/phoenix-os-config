local _, Toolkit = ...
local feature = {id = 'toxiuiDamageMeterVisibility', overrides = 'ToxiUI', section = 'Damage Meter',
    optionsTab = 'Overrides', defaults = {enabled = true}, requires = {{'ElvUI_ToxiUI', 'ToxiUI'}}}

-- ToxiUI's Damage Meter skin turns Blizzard's damageMeterEnabled setting back on through
-- ElvUI's E:SetCVar whenever Blizzard_DamageMeter loads, but only when the player had it
-- off. That single forced write is undone on the next frame (after ToxiUI's own Show()),
-- so Blizzard hides the meter through its normal setting callback. Only the first such
-- write per session is treated as ToxiUI's; the player's own changes use other paths.
local CVAR = 'damageMeterEnabled'

local function isOn(value)
    return value == true or value == 1 or value == '1'
end

function feature:GetAvailability()
    local E = _G.ElvUI and _G.ElvUI[1]
    return not not (E and type(E.SetCVar) == 'function' and C_AddOns and C_AddOns.IsAddOnLoaded
        and C_AddOns.IsAddOnLoaded('ElvUI_ToxiUI') and C_Timer and type(SetCVar) == 'function'
        and type(hooksecurefunc) == 'function')
end

function feature:Restore()
    if feature.running and GetCVar(CVAR) == '1' then SetCVar(CVAR, '0') end
end

function feature:Enable()
    self.running = true
    if self.hooked then return end
    self.hooked = true
    hooksecurefunc(_G.ElvUI[1], 'SetCVar', function(_, cvar, value)
        if cvar ~= CVAR or feature.handled or not feature.running or not isOn(value) then return end
        feature.handled = true
        C_Timer.After(0, feature.Restore)
    end)
end
function feature:Disable()
    self.running = false
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Respect the damage meter setting', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        "Keep Blizzard's damage meter off when you disabled it. ToxiUI still skins it when it is on.")
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
