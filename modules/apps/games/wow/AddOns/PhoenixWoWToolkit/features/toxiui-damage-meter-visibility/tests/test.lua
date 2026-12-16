local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end
hooksecurefunc = function(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end

local cvars, queued = {damageMeterEnabled = '0'}, {}
GetCVar = function(name) return cvars[name] end
SetCVar = function(name, value) cvars[name] = value end
C_Timer = {After = function(_, fn) queued[#queued + 1] = fn end}
local loaded = {ElvUI_ToxiUI = true}
C_AddOns = {IsAddOnLoaded = function(name) return loaded[name] end}
local function flush() local q = queued; queued = {}; for _, fn in ipairs(q) do fn() end end

-- ElvUI's E:SetCVar writes only when the value differs (as in ElvUI's Initialize.lua).
local E = {}
function E:SetCVar(cvar, value)
    local valstr = type(value) == 'boolean' and (value and '1' or '0') or tostring(value)
    if GetCVar(cvar) ~= valstr then SetCVar(cvar, valstr) end
end
ElvUI = {E}

assert(loadfile(root .. '/features/toxiui-damage-meter-visibility/Feature.lua'))('PWT', T)
local f = T.feature
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()

-- ToxiUI's load-time force-enable is undone on the next frame.
E:SetCVar('damageMeterEnabled', '1')
assert(cvars.damageMeterEnabled == '1', 'not undone before ToxiUI finishes')
flush()
assert(cvars.damageMeterEnabled == '0', "the player's off setting is restored")

-- Other CVars and later writes are left alone.
E:SetCVar('damageMeterResetOnNewInstance', '1'); flush()
assert(cvars.damageMeterResetOnNewInstance == '1')
E:SetCVar('damageMeterEnabled', '1'); flush()
assert(cvars.damageMeterEnabled == '1', 'only the first forced write per session is undone')

-- Turning the player's own meter on through Blizzard's path is never touched.
cvars.damageMeterEnabled = '0'
SetCVar('damageMeterEnabled', '1'); flush()
assert(cvars.damageMeterEnabled == '1')

-- Disabled: the hook stays installed but does nothing.
assert(loadfile(root .. '/features/toxiui-damage-meter-visibility/Feature.lua'))('PWT', T)
local g = T.feature; g.settings = {enabled = false}
cvars.damageMeterEnabled = '0'
g:Enable(); g:Disable()
E:SetCVar('damageMeterEnabled', true); flush()
assert(cvars.damageMeterEnabled == '1', 'disabled feature leaves ToxiUI behavior unchanged')

-- Without ToxiUI the feature is unavailable.
loaded.ElvUI_ToxiUI = nil
assert(not g:GetAvailability())
print('ToxiUI damage meter visibility: forced enable undone, other writes kept, disable and availability passed')
