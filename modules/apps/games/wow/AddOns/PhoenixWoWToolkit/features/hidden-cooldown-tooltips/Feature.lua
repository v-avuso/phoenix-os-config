local _, Toolkit = ...
local feature = {id = 'hiddenCooldownTooltips', section = 'Cooldown Manager', optionsTab = 'Tooltip',
    defaults = {enabled = true}}

-- Blizzard's Cooldown Manager viewers. Fading UIs (ToxiUI parents them to the faded
-- player frame) only lower their alpha, so invisible icons still answer the mouse.
local VIEWERS = {'EssentialCooldownViewer', 'UtilityCooldownViewer',
    'BuffIconCooldownViewer', 'BuffBarCooldownViewer'}
local INVISIBLE = 0.05
local MAX_DEPTH = 8

function feature:GetAvailability()
    return not not (GameTooltip and GameTooltip.HookScript)
end

local function usable(frame)
    return type(frame) == 'table' and not (frame.IsForbidden and frame:IsForbidden())
end

-- Returns the owner when it belongs to a Cooldown Manager viewer.
function feature:CooldownOwner(tooltip)
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if not usable(owner) then return nil end
    local viewers = {}
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer then viewers[viewer] = true end
    end
    local frame = owner
    for _ = 1, MAX_DEPTH do
        if viewers[frame] then return owner end
        frame = frame.GetParent and frame:GetParent()
        if not usable(frame) then return nil end
    end
    return nil
end

-- A secret alpha (Midnight) can't be compared. Here it only comes from fade rules
-- driven by secret health while the frame is meant to be faded, so treat it as hidden.
local function invisible(frame)
    local alpha = frame.GetEffectiveAlpha and frame:GetEffectiveAlpha()
    if issecretvalue and issecretvalue(alpha) then return true end
    return (type(alpha) == 'number' and alpha <= INVISIBLE) or (frame.IsVisible and not frame:IsVisible())
end

-- Hide the tooltip while its Cooldown Manager owner is invisible; keep watching a
-- visible owner so a tooltip that outlives a fade-out disappears with the icons.
local watcher = CreateFrame('Frame')
watcher:Hide()
watcher:SetScript('OnUpdate', function(self)
    local tooltip, owner = self.tooltip, self.owner
    if not feature.running or not tooltip or not tooltip:IsShown() or tooltip:GetOwner() ~= owner then
        self.tooltip, self.owner = nil, nil
        self:Hide()
    elseif invisible(owner) then
        self.tooltip, self.owner = nil, nil
        self:Hide()
        tooltip:Hide()
    end
end)

function feature:Check(tooltip)
    if not self.running then return end
    local owner = self:CooldownOwner(tooltip)
    if not owner then return end
    if invisible(owner) then
        tooltip:Hide()
    else
        watcher.tooltip, watcher.owner = tooltip, owner
        watcher:Show()
    end
end

function feature:Enable()
    self.running = true
    if not self.hooked then
        self.hooked = true
        GameTooltip:HookScript('OnShow', function(tooltip) feature:Check(tooltip) end)
    end
end
function feature:Disable()
    self.running = false
    watcher.tooltip, watcher.owner = nil, nil
    watcher:Hide()
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Hide tooltips of hidden cooldowns', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        'No tooltip when you hover Cooldown Manager icons that are faded out.')
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
