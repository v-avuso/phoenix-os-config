-- Load an actual client manifest and initialize Settings with absent optional APIs.
local root, manifest = assert(arg[1]), assert(arg[2])
local developer = arg[3] == 'developer'
local frames = {}
local object
local function noop() end
local methods = {
    SetScript = function(self, event, fn) self.scripts[event] = fn end,
    CreateFontString = function() return object() end,
    CreateTexture = function() return object() end,
    GetID = function() return 42 end,
    GetFrameLevel = function() return 1 end,
    SetShown = function(self, value) self.shown = value end,
    SetAlpha = function(self, value) self.alpha = value end,
    SetEnabled = function(self, value) self.enabled = value end,
    SetChecked = function(self, value) self.checked = value end,
    OverrideText = function(self, value) self.label = value end,
}
function object()
    local value = setmetatable({scripts = {}}, {__index = function(_, key)
        if key == 'Low' or key == 'High' then return nil end
        return methods[key] or noop
    end})
    value.Text = setmetatable({}, {__index = function() return noop end})
    return value
end
CreateFrame = function(_, _, parent)
    local value = object()
    value.parent = parent
    frames[#frames + 1] = value
    return value
end
PanelTemplates_SelectTab, PanelTemplates_DeselectTab, PanelTemplates_TabResize = noop, noop, noop
Settings = {
    RegisterCanvasLayoutCategory = function(panel) return {GetID = function() return 42 end, panel = panel} end,
    RegisterAddOnCategory = noop, OpenToCategory = noop,
}
SlashCmdList = {}
InCombatLockdown = function() return false end
local loaded, onDisk = {}, {ElvUI_ToxiUI = true}
C_AddOns = {IsAddOnLoaded = function(name) return loaded[name] or false end, GetAddOnMetadata = function() return nil end,
    DoesAddOnExist = function(name) return onDisk[name] or false end}
local hover
GameTooltip = {SetOwner = noop, Show = noop, Hide = noop}
GameTooltip_SetTitle, GameTooltip_AddNormalLine = noop, function(_, text) hover = text end
-- What a player reads when hovering a greyed-out frame, or nil when it is usable.
local function explanation(frame)
    for _, cover in ipairs(frames) do
        if cover.parent == frame and cover.shown and cover.scripts.OnEnter then
            assert(frame.alpha < 1, 'looks greyed out')
            hover = nil; cover.scripts.OnEnter(cover)
            return hover
        end
    end
end
UnitClass = function() return 'Druid', 'DRUID' end
local forever = manifest:find('Camelot')
WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = forever and 11 or 1, 11
geterrorhandler = function() return error end
local toolkit = {}
for line in io.lines(root .. '/' .. manifest) do
    if line ~= '' and line:sub(1, 1) ~= '#' then
        assert(loadfile(root .. '/' .. line))('PhoenixWoWToolkit', toolkit)
    end
end
-- Every feature was switched on before its add-on went missing.
PhoenixWoWToolkitDB = {developer = developer or nil, features = {}}
for _, feature in ipairs(toolkit.features) do
    if feature.requires then
        PhoenixWoWToolkitDB.features[feature.id] = {enabled = true}
        feature.Enable = function() error(feature.id .. ' started without its add-on') end
    end
end
frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
assert(toolkit.initialized)
for _, feature in ipairs(toolkit.features) do
    assert(not feature.failed, feature.failed)
    assert(feature.hasSettings, feature.id .. ' has settings')
    local text = explanation(feature.settingsArea)
    if feature.requires then
        assert(not feature.active and feature.settings.enabled, 'off for now, choice kept')
        assert(text:find('Needs the add-on ' .. feature.requires[1][2] .. ',', 1, true), text)
    else
        assert(not text, feature.id .. ' needs no other add-on')
    end
end
for _, id in ipairs({'opieVisualDelay', 'wowProButtonBar', forever and 'elvuiHoldToCast' or 'elvuiSmoothFades'}) do
    assert(toolkit.byID[id].requires, id .. ' names the add-on it needs')
end
if toolkit.byID.toxiuiDamageMeterVisibility then
    assert(explanation(toolkit.byID.toxiuiDamageMeterVisibility.settingsArea):find('installed but not loaded'))
end
local tooltips = toolkit.byID.universalItemTooltips
assert(tooltips.settings.appearance == 'dialogueUI' and tooltips.dropdown.label == 'Default', 'shows what is used')
for _, checkbox in pairs(tooltips.previewCheckboxes) do
    assert(explanation(checkbox):find('Dialogue UI, which is not installed', 1, true))
end
-- Once the add-ons are there, the settings are usable again.
loaded.DialogueUI, loaded.OPie = true, true
frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'OPie')
toolkit.panel.OnRefresh()
assert(tooltips.dropdown.label == 'Dialogue UI')
for _, checkbox in pairs(tooltips.previewCheckboxes) do assert(not explanation(checkbox)) end
if toolkit.byID.opieHideActive then
    assert(explanation(toolkit.byID.opieHideActive.settingsArea):find('prepared copy of OPie', 1, true))
end
assert(toolkit.byID.objectiveTracker.active, 'needs no other add-on')
assert(not toolkit.byID.wowProButtonBar.active, 'waits for WoW-Pro')
assert(toolkit.selectedOptionsTab == 'Tooltip')
local combat = toolkit.byID.combatTracking
assert(toolkit.tabButtons.Combat.shown == developer and (combat.settings ~= nil) == developer, 'combat tracking is in development')
assert(not combat.active and combat.defaults.enabled == false, 'off until switched on')
assert(toolkit.byID.opieVisualDelay.defaults.enabled, 'works without a setup step')
assert(SLASH_PHOENIXWOWTOOLKIT1 == '/pwt')
if forever then
    assert(toolkit.byID.elvuiHoldToCast)
end
print(manifest .. (developer and ' (developer)' or '') .. ': all files load, start without optional add-ons and grey out what needs them')
