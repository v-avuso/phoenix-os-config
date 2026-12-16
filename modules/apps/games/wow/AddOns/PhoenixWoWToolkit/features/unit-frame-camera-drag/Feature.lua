local _, Toolkit = ...
local drag = CreateFrame('Frame')
drag:Hide()
local feature = {id = 'unitFrameCameraDrag', overrides = 'Blizzard UI', section = 'Unit frames', defaults = {enabled = true}}

-- Distance in UI units the cursor must travel before a held right button turns the
-- camera. Smaller movements stay a click, so the unit menu still opens.
local THRESHOLD = 6
local MAX_DEPTH = 4

function feature:GetAvailability()
    return type(MouselookStart) == 'function' and type(MouselookStop) == 'function'
        and type(GetMouseFoci) == 'function' and type(IsMouseButtonDown) == 'function'
end

local function unitFrame(frame)
    for _ = 1, MAX_DEPTH do
        if type(frame) ~= 'table' or (frame.IsForbidden and frame:IsForbidden()) then return nil end
        if frame == WorldFrame then return nil end
        local unit = frame.GetAttribute and frame:GetAttribute('unit')
        if type(unit) == 'string' and unit ~= '' then return frame end
        frame = frame.GetParent and frame:GetParent()
    end
    return nil
end

-- Any secure unit button (ElvUI/oUF, Blizzard, other unit frame add-ons) under the cursor.
function feature:UnitFrameUnderCursor()
    local foci = GetMouseFoci()
    return unitFrame(foci and foci[1])
end

-- ElvUI's oUF fader keeps a hovered frame visible while it holds the mouse, and a
-- drag keeps that hold. While turning, drop only its hover condition so the frame
-- follows its other fader rules (combat, health, target...). Skipped when hover is
-- the only rule, because an empty fader forces the frame fully visible.
local function hoverFader(frame)
    local fader = type(frame) == 'table' and frame.Fader
    if type(fader) ~= 'table' or fader.Hover ~= true or (tonumber(fader.count) or 0) < 2
        or type(fader.SetOption) ~= 'function' or type(fader.ForceUpdate) ~= 'function' then
        return nil
    end
    return fader
end

function feature:ReleaseHover(frame)
    local fader = hoverFader(frame)
    if not fader then return end
    if pcall(fader.SetOption, fader, 'Hover', false) then
        drag.fader = fader
        pcall(fader.ForceUpdate, fader)
    end
end

function feature:RestoreHover()
    local fader = drag.fader
    drag.fader = nil
    -- Leave the option alone if ElvUI reconfigured it during the drag.
    if fader and fader.Hover == false then
        pcall(fader.SetOption, fader, 'Hover', true)
        pcall(fader.ForceUpdate, fader)
    end
end


function feature:Finish()
    if drag.turning and IsMouselooking and IsMouselooking() then MouselookStop() end
    self:RestoreHover()
    drag.x, drag.y, drag.turning, drag.frame = nil, nil, false, nil
    drag:Hide()
end

drag:SetScript('OnUpdate', function(self)
    if not feature.running or not IsMouseButtonDown('RightButton') then
        feature:Finish()
        return
    end
    if self.turning then return end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    local dx, dy = (x - self.x) / scale, (y - self.y) / scale
    if dx * dx + dy * dy >= THRESHOLD * THRESHOLD then
        self.turning = true
        if not (IsMouselooking and IsMouselooking()) then MouselookStart() end
        feature:ReleaseHover(self.frame)
    end
end)

function feature:OnMouseDown(button)
    if not self.running or button ~= 'RightButton' or drag:IsShown() then return end
    if IsMouselooking and IsMouselooking() then return end
    local frame = self:UnitFrameUnderCursor()
    if not frame then return end
    drag.frame = frame
    drag.x, drag.y = GetCursorPosition()
    drag.turning = false
    drag:Show()
end

local events = CreateFrame('Frame')
events:SetScript('OnEvent', function(_, event, button)
    if event == 'GLOBAL_MOUSE_DOWN' then
        feature:OnMouseDown(button)
    elseif button == 'RightButton' and drag:IsShown() then
        feature:Finish()
    end
end)

function feature:Enable()
    self.running = true
    events:RegisterEvent('GLOBAL_MOUSE_DOWN')
    events:RegisterEvent('GLOBAL_MOUSE_UP')
end
function feature:Disable()
    self.running = false
    events:UnregisterAllEvents()
    if drag:IsShown() then self:Finish() end
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Turn camera when right-dragging over unit frames', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        'Hold right-click and move over a unit frame to turn like in the world. A plain right-click still opens the menu.')
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
