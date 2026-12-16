local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end

-- Secret values are modeled as tables.
local SECRET = {}
local function secret(v) return setmetatable({value = v}, SECRET) end
issecretvalue = function(v) return getmetatable(v) == SECRET end
local function plain(v) if issecretvalue(v) then return v.value end; return v end
local health, healthSecret = 50, true
UnitHealth = function() return healthSecret and secret(health) or health end
UnitHealthPercent = function(unit, predicted, curve)
    assert(unit == 'player' and predicted == false)
    return secret(curve:Evaluate(health / 100))
end
Enum = {LuaCurveType = {Step = 'step'}}
C_CurveUtil = {CreateCurve = function()
    local c = {points = {}}
    function c:SetType(t) assert(t == 'step') end
    function c:ClearPoints() self.points = {} end
    function c:AddPoint(x, y) self.points[#self.points + 1] = {x, y} end
    function c:Evaluate(x) local y; for _, p in ipairs(self.points) do if x >= p[1] then y = p[2] end end; return y end
    return c
end}
local hooks = 0
hooksecurefunc = function(t, name, fn)
    local orig = t[name]; hooks = hooks + 1
    t[name] = function(...) orig(...); fn(...) end
end
local events
CreateFrame = function()
    events = {registered = {}}
    function events:RegisterEvent(e) self.registered[e] = true end
    function events:RegisterUnitEvent(e, unit) assert(unit == 'player'); self.registered[e] = true end
    function events:UnregisterAllEvents() self.registered = {} end
    function events:SetScript(_, fn) self.handler = fn end
    return events
end
ElvUI = {}

local bar = {alpha = 1, ignore = false}
function bar:GetAlpha() return self.alpha end
function bar:SetAlpha(a) self.alpha = a end
function bar:IsIgnoringParentAlpha() return self.ignore end
function bar:SetIgnoreParentAlpha(v) self.ignore = v end
local player = {alpha = 1, Health = bar, Fader = {Health = true, MaxAlpha = 1, MinAlpha = 0}}
function player:IsForbidden() return false end
function player:GetAlpha() return self.alpha end
function player:SetAlpha(a) assert(not issecretvalue(a), 'frame alpha stays plain'); self.alpha = a end
function player.Fader:ForceUpdate() player:SetAlpha(0) end
-- What the player sees of the health bar.
local function seen() return bar.ignore and plain(bar.alpha) or player.alpha * plain(bar.alpha) end

assert(loadfile(root .. '/features/player-frame-health-fade/Feature.lua'))('PWT', T)
local f = T.feature
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()
assert(not f.frame and events.registered.UNIT_HEALTH)
ElvUF_Player = player
events.handler(events, 'PLAYER_ENTERING_WORLD')
assert(f.frame == player and hooks == 1)
assert(player.alpha == 0 and seen() == 1, 'hurt with secret health: health bar stays, frame fades')

health = 100; events.handler(events, 'UNIT_HEALTH', 'player')
assert(seen() == 0, 'full health: bar fades with the frame')
health = 40; events.handler(events, 'UNIT_HEALTH', 'player')
assert(seen() == 1, 'damage while faded shows the bar again')

health = 100; player:SetAlpha(0.5)
assert(seen() == 0.5, 'full health follows the fade animation')
health = 40; player:SetAlpha(0.5)
assert(seen() == 1, 'hurt: no fade for the bar')

player:SetAlpha(1)
assert(not bar.ignore and bar.alpha == 1, 'visible frame restores the bar')

healthSecret = false; player:SetAlpha(0)
assert(not bar.ignore, 'readable health is left to ElvUI')
healthSecret = true; player.Fader.Health = false; player:SetAlpha(0)
assert(not bar.ignore, 'respect a disabled ElvUI Health rule')
player.Fader.Health = true

player:SetAlpha(0); assert(seen() == 1)
f:Disable()
assert(not bar.ignore and bar.alpha == 1, 'disable restores the bar')
player:SetAlpha(0); assert(not bar.ignore, 'disabled hook is inert')
f:Enable()
assert(hooks == 1, 'hook once')
print('Player frame health fade: secret health, health events, fade ticks, readable health, ElvUI rule and disable passed')
