local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end
hooksecurefunc = function(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end

local E = {}
function E:UIFrameFade_OnUpdate() end
local function frame(script, forbidden) return {script = script, forbidden = forbidden,
    IsForbidden = function(self) return self.forbidden end,
    GetScript = function(self, name) assert(not self.forbidden); return self.script end} end
local manager = frame(nil); manager.delay = 0.05
local frames = {frame(nil, true), frame(function() end), manager}
EnumerateFrames = function(f)
    if not f then return frames[1] end
    for i, x in ipairs(frames) do if x == f then return frames[i + 1] end end
end
function E:UIFrameFade() manager.script = E.UIFrameFade_OnUpdate end
ElvUI = {E}

assert(loadfile(root .. '/features/elvui-smooth-fades/Feature.lua'))('PWT', T)
local f = T.feature
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()
assert(manager.delay == 0.05, 'nothing found before a fade runs')
E:UIFrameFade()
assert(manager.delay == 0, 'fade manager runs every frame')
f:Disable(); assert(manager.delay == 0.05, 'disable restores the delay')
f:Enable(); assert(manager.delay == 0)
f:Disable()

-- Unknown ElvUI internals: nothing altered.
local f2 = {}
manager.delay, manager.script = 0.05, nil
E.UIFrameFade_OnUpdate = function() end
assert(loadfile(root .. '/features/elvui-smooth-fades/Feature.lua'))('PWT', T)
local g = T.feature; g.settings = {enabled = true}
function E:UIFrameFade() manager.script = function() end end
g:Enable(); E:UIFrameFade()
assert(manager.delay == 0.05 and not g.manager, 'unrecognized manager is left alone')
print('ElvUI smooth fades: lazy discovery, per-frame delay, restore and unknown-internals fallback passed')
