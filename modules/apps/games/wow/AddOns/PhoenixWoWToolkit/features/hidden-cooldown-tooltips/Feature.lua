local _, Toolkit = ...
local feature = {id = 'hiddenCooldownTooltips', overrides = 'Blizzard UI', section = 'Cooldown Manager', optionsTab = 'Overrides',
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

local function inViewer(start)
    if not usable(start) then return nil end
    local viewers = {}
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer then viewers[viewer] = true end
    end
    local frame = start
    for _ = 1, MAX_DEPTH do
        if viewers[frame] then return start end
        frame = frame.GetParent and frame:GetParent()
        if not usable(frame) then return nil end
    end
    return nil
end

-- The Cooldown Manager frame behind the tooltip: its owner, or the hovered frame
-- when the tooltip is anchored elsewhere (default/cursor anchors).
function feature:CooldownOwner(tooltip)
    local owner = inViewer(tooltip.GetOwner and tooltip:GetOwner())
    if owner then return owner end
    local foci = GetMouseFoci and GetMouseFoci()
    return inViewer(foci and foci[1])
end

-- A secret alpha (Midnight) can't be compared; treat it as hidden.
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
    if not feature.running or not tooltip or not tooltip:IsShown() or tooltip:GetOwner() ~= self.anchor then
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
        watcher.tooltip, watcher.owner, watcher.anchor = tooltip, owner, tooltip:GetOwner()
        watcher:Show()
    end
end

function feature:Enable()
    self.running = true
    if not self.hooked then
        self.hooked = true
        GameTooltip:HookScript('OnShow', function(tooltip) feature:Check(tooltip) end)
        -- A tooltip moving between icons can stay shown without a new OnShow.
        hooksecurefunc(GameTooltip, 'SetOwner', function(tooltip)
            if tooltip:IsShown() then feature:Check(tooltip) end
        end)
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
