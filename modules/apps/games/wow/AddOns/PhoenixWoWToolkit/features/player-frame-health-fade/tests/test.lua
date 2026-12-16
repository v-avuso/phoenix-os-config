local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end

-- Secret values are modeled as tables; the frame records the last alpha it got.
local SECRET = {}
local function secret(v) return setmetatable({value = v}, SECRET) end
issecretvalue = function(v) return getmetatable(v) == SECRET end
local health, maxHealth, healthSecret = 50, 100, true
UnitHealth = function() return healthSecret and secret(health) or health end
UnitHealthPercent = function(unit, predicted, curve)
    assert(unit == 'player' and predicted == false)
    return secret(curve:Evaluate(health / maxHealth))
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
local hooks = {}
hooksecurefunc = function(t, name, fn)
    local orig = t[name]; hooks[#hooks + 1] = name
    t[name] = function(...) orig(...); fn(...) end
end
local events
CreateFrame = function()
    events = {registered = {}}
    function events:RegisterEvent(e) self.registered[e] = true end
    function events:UnregisterAllEvents() self.registered = {} end
    function events:SetScript(_, fn) self.handler = fn end
    return events
end
ElvUI = {}

local updates = 0
local player = {Fader = {Health = true, MaxAlpha = 1, MinAlpha = 0}}
function player:IsForbidden() return false end
function player:SetAlpha(a) self.alpha = a end
-- ElvUI's decision ignores secret health: faded out of combat.
local elvTarget = 0
function player.Fader:ForceUpdate() updates = updates + 1; player:SetAlpha(elvTarget) end
local function shown() local a = player.alpha; if issecretvalue(a) then a = a.value end; return a end
local function plain(a) if issecretvalue(a) then return a.value end; return a end
-- A Cooldown Manager viewer ToxiUI parented to the player frame, at 80% own opacity.
local viewer = {alpha = 0.8}
function viewer:GetParent() return player end
function viewer:IsForbidden() return false end
function viewer:GetAlpha() return self.alpha end
function viewer:SetAlpha(a) self.alpha = a end
EssentialCooldownViewer = viewer
local function cdm() return plain(player.alpha) * plain(viewer.alpha) end

assert(loadfile(root .. '/features/player-frame-health-fade/Feature.lua'))('PWT', T)
local f = T.feature
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()
assert(not f.frame, 'wait for ElvUI to create the player frame')
ElvUF_Player = player
events.handler(events, 'PLAYER_ENTERING_WORLD')
assert(f.frame == player and #hooks == 2, 'frame and attached viewer hooked')
assert(shown() == 1, 'hurt with secret health: stay visible')
assert(cdm() == 0, 'attached cooldown viewers keep their fade while hurt')

health = 100; player.Fader:ForceUpdate()
assert(shown() == 0, 'full health: ElvUI fade applies')
assert(plain(viewer.alpha) == 0.8 and cdm() == 0, 'full health: viewers keep their own opacity')

health = 40; player:SetAlpha(0.5)
assert(shown() == 1, 'mid-fade ticks follow health')
health = 100; player:SetAlpha(0.5)
assert(shown() == 0.5, 'full health keeps the fade animation value')
assert(math.abs(cdm() - 0.4) < 1e-9, 'viewers fade with ElvUI')
health = 40; player:SetAlpha(0.5)
assert(math.abs(cdm() - 0.4) < 1e-9, 'viewers fade with ElvUI while hurt too')
viewer:SetAlpha(0.6)
assert(math.abs(cdm() - 0.3) < 1e-9, 'a new owner opacity is followed')

player:SetAlpha(1)
assert(player.alpha == 1, 'ElvUI showing the frame is untouched')
assert(viewer.alpha == 0.6, 'viewers get their own plain opacity back')
health = 100; viewer:SetAlpha(0.8)

healthSecret = false; health = 50; player:SetAlpha(0)
assert(player.alpha == 0, 'readable health is left to ElvUI')

healthSecret = true; player.Fader.Health = false; player:SetAlpha(0)
assert(player.alpha == 0, 'respect a disabled ElvUI Health rule')
player.Fader.Health = true

health = 50; player:SetAlpha(0); assert(shown() == 1)
local before = updates
f:Disable()
assert(updates == before + 1 and player.alpha == 0, 'disable hands alpha back to ElvUI')
assert(viewer.alpha == 0.8, 'disable restores viewer opacity')
player:SetAlpha(0); assert(player.alpha == 0, 'disabled hook is inert')
f:Enable()
assert(#hooks == 2, 'hook once')
print('Player frame health fade: secret health, attached viewer compensation, fade ticks, readable health, ElvUI rule and disable passed')
