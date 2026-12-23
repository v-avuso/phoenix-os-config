PanelTemplates_SelectTab = function(tab) tab:SetEnabled(false) end
PanelTemplates_DeselectTab = function(tab) tab:SetEnabled(true) end
PanelTemplates_TabResize = function() end
local source = assert(arg[1])
local frames = {}
local function frame()
    local f = { scripts = {}, labels = {} }
    function f:RegisterEvent() end
    function f:SetScript(event, fn) self.scripts[event] = fn end
    function f:SetPoint() end
    function f:SetSize() end
    function f:SetHeight() end
    function f:SetShown(value) self.hidden=not value end
    function f:SetEnabled(value) self.enabled=value end
    function f:SetText(value) self.text=value end
    function f:SetVerticalScroll() end
    function f:SetScrollChild(child) self.child = child end
    function f:Hide() self.hidden = true end
    function f:CreateFontString()
        local l = {}
        function l:SetPoint() end
        function l:SetJustifyH() end
        function l:SetText(text) self.text = text end
        self.labels[#self.labels + 1] = l
        return l
    end
    frames[#frames + 1] = f
    return f
end
CreateFrame = frame
local category = { GetID = function() return 42 end }
Settings = {
    RegisterCanvasLayoutCategory = function(panel) category.panel = panel; return category end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) assert(id == 42) end,
}
SlashCmdList = {}
local toolkit = {}
assert(loadfile(source .. '/Core.lua'))('PhoenixWoWToolkit', toolkit)
assert(loadfile(source .. '/Options.lua'))('PhoenixWoWToolkit', toolkit)
if arg[2] == 'empty' then
    frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
    assert(toolkit.initialized and #toolkit.features == 0)
    assert(type(PhoenixWoWToolkitDB.features) == 'table')
    category.panel.OnRefresh()
    assert(SLASH_PHOENIXWOWTOOLKIT1 == '/pwt')
    SlashCmdList.PHOENIXWOWTOOLKIT()
    print('Core: empty feature set initializes and opens settings')
    return
end
local function feature(id, section)
    local f = { id = id, section = section, defaults = { enabled = true }, starts = 0, stops = 0 }
    function f:GetAvailability() return true end
    function f:Enable() self.starts = self.starts + 1 end
    function f:Disable() self.stops = self.stops + 1 end
    function f:RegisterSettings(_, y) return y - 40 end
    function f:RefreshSettings() end
    return toolkit:RegisterFeature(f)
end
if arg[2] == 'extensions' then
    local f = feature('extension', 'ElvUI'); f.optionsTab = 'Extensions'
    frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
    assert(toolkit.selectedOptionsTab == 'Overrides', 'legacy Extensions maps to add-on overrides')
    assert(toolkit.content == toolkit.contents['Overrides:ElvUI'] and toolkit.selectedOverride == 'ElvUI')
    assert(#toolkit.content.labels == 0, 'an add-on page does not repeat its name as a heading')
    assert(toolkit.contents.Tooltip.labels[1].text == 'No options available yet.')
    print('Core: override-only settings select the populated add-on page')
    return
end
if arg[2] == 'developer' then
    -- The same start for a player and, after /pwt dev and a reload, for a developer.
    local unfinished = feature('unfinished', 'Unfinished'); unfinished.optionsTab = 'Combat'
    unfinished.inDevelopment = true
    local ready = feature('ready', 'Ready'); ready.optionsTab = 'Tooltip'
    local developer = arg[3] == 'on'
    PhoenixWoWToolkitDB = {developer = developer or nil, features = {unfinished = {enabled = true, value = 7}}}
    frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
    assert(ready.active and (unfinished.active or false) == developer, 'only a developer gets it')
    assert(toolkit.tabButtons.Combat.hidden == not developer, 'no empty page for players')
    assert(#toolkit.contents.Combat.labels == 1)
    assert(PhoenixWoWToolkitDB.features.unfinished.value == 7, 'saved choices stay')
    local late = {id = 'late', defaults = {enabled = true}, inDevelopment = true,
        GetAvailability = function() return true end, Enable = function() end,
        RegisterSettings = function(_, _, y) return y end, RefreshSettings = function() end}
    toolkit:RegisterFeature(late)
    assert((late.active or false) == developer, 'also when registered later')
    local said
    print = function(text) said = text end
    SlashCmdList.PHOENIXWOWTOOLKIT(' DEV ')
    assert((PhoenixWoWToolkitDB.developer or false) == not developer and said:find('/reload', 1, true))
    SlashCmdList.PHOENIXWOWTOOLKIT('dev')
    assert((PhoenixWoWToolkitDB.developer or false) == developer, 'the same command switches back')
    io.write('Core: features in development are ', developer and 'offered' or 'hidden', '\n')
    return
end
if arg[2] == 'failures' then
    local errors = {}
    geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
    local before = feature('before', 'Page')
    local check, start = feature('check', 'Page'), feature('start', 'Page')
    local stop, page = feature('stop', 'Page'), feature('page', 'Page')
    local after = feature('after', 'Page')
    function check:GetAvailability() error('no check') end
    function start:Enable() self.starts = self.starts + 1; error('no start') end
    function stop:Disable() self.stops = self.stops + 1; error('no stop') end
    function page:RegisterSettings() error('no settings') end
    frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
    assert(before.active and after.active and stop.active, 'the others start')
    assert(not check.active and not start.active and start.stops == 1, 'a partial start is undone')
    assert(SLASH_PHOENIXWOWTOOLKIT1 == '/pwt' and toolkit.panel, 'settings stay reachable')
    assert(#errors == 3, 'check, start and settings are reported')
    stop.settings.enabled = false
    toolkit:RefreshFeatures(); toolkit:RefreshFeatures()
    assert(#errors == 4 and start.starts == 1 and stop.stops == 1, 'no retry before a reload')
    category.panel.OnRefresh()
    local text = ''
    for _, label in ipairs(toolkit.contents['Overrides:Page'].labels) do text = text .. (label.text or '') .. '\n' end
    for _, reason in ipairs({'no check', 'no start', 'no stop', 'no settings'}) do
        assert(text:find(reason, 1, true), 'settings name the failure: ' .. reason)
    end
    print('Core: one failing feature neither stops the others nor the settings')
    return
end
local a = feature('a', 'Shared section')
PhoenixWoWToolkitDB = { features = { a = { enabled = false }, unrelated = { value = 7 } } }
frames[1].scripts.OnEvent(frames[1], 'ADDON_LOADED', 'PhoenixWoWToolkit')
assert(not a.active and PhoenixWoWToolkitDB.features.unrelated.value == 7)
assert(PhoenixWoWToolkit == toolkit and toolkit.apiVersion == 1)
local c = feature('c', 'Tooltips'); c.optionsTab='Tooltip'
local b = feature('b', 'Shared section') -- External registration after core initialization.
assert(b.active and b.starts == 1 and toolkit.optionsDirty)
category.panel.OnRefresh()
local sectionCount = 0
local d = feature('d', 'Shared section'); d.overrides = 'Blizzard UI'
local e = feature('e', 'Other section'); e.overrides = 'Blizzard UI'
category.panel.OnRefresh()
for _, label in ipairs(toolkit.contents['Overrides:Blizzard UI'].labels) do
    if label.text == 'Shared section' or label.text == 'Other section' then sectionCount = sectionCount + 1 end
end
assert(sectionCount == 2, 'sections inside an add-on page keep one heading each')
-- Features without a tab are overrides, one page per overridden add-on.
local shared = toolkit.contents['Overrides:Shared section']
assert(shared and toolkit.content == shared, 'open on the first tab that had features')
assert(toolkit.contents.Tooltip.hidden)
assert(not toolkit.subTabButtons['Shared section'].hidden)
toolkit.tabButtons.Tooltip.scripts.OnClick()
assert(toolkit.content==toolkit.contents.Tooltip and shared.hidden)
assert(toolkit.subTabButtons['Shared section'].hidden, 'sub-tabs only on the overrides tab')
assert(toolkit.content.labels[1].text=='Tooltips','tooltip features have their own page')
local combatFeature=feature('combat','Combat Tracking'); combatFeature.optionsTab='Combat'
category.panel.OnRefresh()
toolkit.tabButtons.Combat.scripts.OnClick()
assert(toolkit.content==toolkit.contents.Combat and toolkit.contents.Tooltip.hidden)
assert(toolkit.content.labels[1].text=='Combat Tracking')
local extension=feature('extension','ElvUI'); extension.optionsTab='Extensions'
category.panel.OnRefresh()
toolkit.tabButtons.Overrides.scripts.OnClick()
assert(toolkit.content == toolkit.contents['Overrides:Shared section'], 'remember the last add-on page')
toolkit.subTabButtons.ElvUI.scripts.OnClick()
assert(toolkit.content == toolkit.contents['Overrides:ElvUI'])
toolkit.tabButtons.Combat.scripts.OnClick(); toolkit.tabButtons.Overrides.scripts.OnClick()
assert(toolkit.content == toolkit.contents['Overrides:ElvUI'])
a.settings.enabled = true; toolkit:RefreshFeatures()
b.settings.enabled = false; toolkit:RefreshFeatures()
assert(a.active and not b.active and a.starts == 1 and b.stops == 1)
assert(not pcall(function() feature('a', 'Duplicate') end))
assert(SLASH_PHOENIXWOWTOOLKIT1 == '/pwt'); SlashCmdList.PHOENIXWOWTOOLKIT()
print('Core: saved preferences, late external registration, shared sections, independent toggles and /pwt passed')
