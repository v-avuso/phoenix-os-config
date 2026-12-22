-- Load an actual client manifest and initialize Settings with absent optional APIs.
local root, manifest = assert(arg[1]), assert(arg[2])
local frames = {}
local object
local function noop() end
local methods = {
    SetScript = function(self, event, fn) self.scripts[event] = fn end,
    CreateFontString = function() return object() end,
    CreateTexture = function() return object() end,
    GetID = function() return 42 end,
}
function object()
    local value = setmetatable({scripts = {}}, {__index = function(_, key)
        if key == 'Low' or key == 'High' then return nil end
        return methods[key] or noop
    end})
    value.Text = setmetatable({}, {__index = function() return noop end})
    return value
end
CreateFrame = function()
    local value = object()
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
C_AddOns = {IsAddOnLoaded = function() return false end, GetAddOnMetadata = function() return nil end}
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
frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
assert(toolkit.initialized)
for _, feature in ipairs(toolkit.features) do
    assert(not feature.failed, feature.failed)
    assert(feature.hasSettings, feature.id .. ' has settings')
end
assert(toolkit.byID.objectiveTracker.active, 'needs no other add-on')
assert(not toolkit.byID.wowProButtonBar.active, 'waits for WoW-Pro')
assert(toolkit.selectedOptionsTab == 'Tooltip')
assert(SLASH_PHOENIXWOWTOOLKIT1 == '/pwt')
if forever then
    assert(toolkit.byID.elvuiHoldToCast)
    assert(toolkit.byID.combatTracking.settings.enabled == false)
    assert(toolkit.byID.opieVisualDelay.settings.enabled == false)
end
print(manifest .. ': all files load, start without optional add-ons and show their settings')
