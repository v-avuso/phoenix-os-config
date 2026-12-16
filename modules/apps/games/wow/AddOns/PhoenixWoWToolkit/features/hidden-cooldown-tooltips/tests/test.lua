local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end

local function frame(parent, alpha)
    local f = {parent = parent, alpha = alpha or 1, shown = true}
    function f:GetParent() return self.parent end
    function f:IsForbidden() return false end
    function f:GetEffectiveAlpha()
        local a, p = self.alpha, self.parent
        while p do a = a * p.alpha; p = p.parent end
        return a
    end
    function f:IsVisible() return self.shown end
    return f
end
local created = {}
CreateFrame = function()
    local f = {shown = false, scripts = {}}
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    created[#created + 1] = f
    return f
end
local hides = 0
local focus
GetMouseFoci = function() return {focus} end
hooksecurefunc = function(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end
GameTooltip = {shown = false, scripts = {}}
function GameTooltip:HookScript(name, fn) self.scripts[name] = fn end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsShown() return self.shown end
function GameTooltip:Hide() self.shown = false; hides = hides + 1 end
function GameTooltip:Show(owner) self.owner = owner; self.shown = true; self.scripts.OnShow(self) end
function GameTooltip:SetOwner(owner) self.owner = owner end
function GameTooltip:Reown(owner) self:SetOwner(owner) end

local playerFrame = frame(nil, 0)
EssentialCooldownViewer = frame(playerFrame)
local icon = frame(EssentialCooldownViewer)
local bar = frame(frame(nil))

assert(loadfile(root .. '/features/hidden-cooldown-tooltips/Feature.lua'))('PWT', T)
local f = T.feature
local watcher = created[1]
f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable()

GameTooltip:Show(icon)
assert(not GameTooltip.shown and hides == 1, 'hide the tooltip of a faded cooldown icon')
GameTooltip:Show(bar)
assert(GameTooltip.shown and hides == 1, 'other tooltips are untouched')

playerFrame.alpha = 1
GameTooltip:Show(icon)
assert(GameTooltip.shown and watcher.shown, 'a visible cooldown icon keeps its tooltip')
watcher.scripts.OnUpdate(watcher)
assert(GameTooltip.shown, 'still visible')
playerFrame.alpha = 0
watcher.scripts.OnUpdate(watcher)
assert(not GameTooltip.shown and not watcher.shown, 'tooltip follows a later fade-out')

playerFrame.alpha = 1
GameTooltip:Show(icon); GameTooltip:Show(bar)
playerFrame.alpha = 0
watcher.scripts.OnUpdate(watcher)
assert(GameTooltip.shown and not watcher.shown, 'a new owner ends the watch')

icon.alpha = 0; playerFrame.alpha = 1
GameTooltip:Show(icon)
assert(not GameTooltip.shown, 'an icon faded by itself is also hidden')

icon.alpha = 1; playerFrame.alpha = 0
f:Disable()
GameTooltip:Show(icon)
assert(GameTooltip.shown and not watcher.shown, 'disabled feature leaves tooltips alone')

local SECRET = {}
issecretvalue = function(v) return getmetatable(v) == SECRET end
f:Enable()
local secretIcon = frame(EssentialCooldownViewer)
function secretIcon:GetEffectiveAlpha() return setmetatable({}, SECRET) end
GameTooltip:Show(secretIcon)
assert(not GameTooltip.shown, 'secret alpha (health-driven fade) counts as hidden')
f:Disable()

f:Enable()
icon.alpha = 1; playerFrame.alpha = 0
focus = icon; GameTooltip:Show(UIParentStub or {})
assert(not GameTooltip.shown, 'tooltip anchored elsewhere over a hidden icon is hidden')
focus = nil
GameTooltip:Show(bar); assert(GameTooltip.shown)
GameTooltip:SetOwner(icon)
assert(not GameTooltip.shown, 'moving an already shown tooltip to a hidden icon hides it')
f:Disable()

local forbidden = frame(EssentialCooldownViewer, 0)
function forbidden:IsForbidden() return true end
f:Enable()
GameTooltip:Show(forbidden)
assert(GameTooltip.shown, 'forbidden owners are skipped')
print('Hidden cooldown tooltips: faded owners, later fade-out, owner change and disable passed')
