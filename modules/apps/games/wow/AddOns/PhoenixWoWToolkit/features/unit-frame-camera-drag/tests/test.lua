local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end

local created = {}
CreateFrame = function()
    local f = {shown = false, scripts = {}, events = {}}
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterAllEvents() self.events = {} end
    created[#created + 1] = f
    return f
end
local function frame(parent, unit)
    local f = {parent = parent, unit = unit}
    function f:GetParent() return self.parent end
    function f:IsForbidden() return false end
    function f:GetAttribute(key) if key == 'unit' then return self.unit end end
    return f
end
WorldFrame = frame(nil)
UIParent = frame(nil)
function UIParent:GetEffectiveScale() return 2 end
local playerButton = frame(UIParent, 'player')
local healthBar = frame(playerButton)
local bagButton = frame(UIParent)

local focus, down, cx, cy, looking, starts, stops = WorldFrame, false, 0, 0, false, 0, 0
GetMouseFoci = function() return {focus} end
IsMouseButtonDown = function(b) return b == 'RightButton' and down end
GetCursorPosition = function() return cx, cy end
IsMouselooking = function() return looking end
MouselookStart = function() looking = true; starts = starts + 1 end
MouselookStop = function() looking = false; stops = stops + 1 end

assert(loadfile(root .. '/features/unit-frame-camera-drag/Feature.lua'))('PWT', T)
local f = T.feature
local drag, events = created[1], created[2]
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()
assert(events.events.GLOBAL_MOUSE_DOWN and events.events.GLOBAL_MOUSE_UP)
local function press(target) focus = target; down = true; events.scripts.OnEvent(events, 'GLOBAL_MOUSE_DOWN', 'RightButton') end
local function move(x, y) cx, cy = x, y; if drag.shown then drag.scripts.OnUpdate(drag) end end
local function release() down = false; events.scripts.OnEvent(events, 'GLOBAL_MOUSE_UP', 'RightButton') end

press(healthBar); move(5, 5); release()
assert(starts == 0 and not drag.shown, 'a small movement stays a plain right-click')

press(healthBar); move(20, 0)
assert(starts == 1 and looking, 'dragging from a unit frame child turns the camera')
move(200, 0)
assert(starts == 1, 'start once per drag')
release()
assert(stops == 1 and not looking and not drag.shown, 'release stops turning')

press(playerButton); move(20, 0); down = false; move(20, 0)
assert(stops == 2 and not looking, 'a missed release event is caught by polling')

press(WorldFrame); move(50, 0); release()
press(bagButton); move(50, 0); release()
assert(starts == 2, 'world and ordinary frames keep native behavior')

focus = playerButton; down = true
events.scripts.OnEvent(events, 'GLOBAL_MOUSE_DOWN', 'LeftButton'); move(50, 0); down = false
assert(starts == 2, 'left button is ignored')

looking = true
press(playerButton); move(80, 0); release()
assert(starts == 2 and looking, 'existing mouselook is left alone')
looking = false

local forbidden = frame(UIParent, 'player'); function forbidden:IsForbidden() return true end
press(forbidden); move(50, 0); release()
assert(starts == 2, 'forbidden frames are skipped')

press(playerButton); move(20, 0)
f:Disable()
assert(not looking and not drag.shown and not next(events.events), 'disable ends an active drag')
print('Unit frame camera drag: threshold, start/stop, polling fallback, scope and disable passed')
