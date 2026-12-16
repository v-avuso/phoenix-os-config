local _, Toolkit = ...
local feature = {id = 'playerFrameHealthFade', section = 'Unit frames', defaults = {enabled = true},
    dependencies = {'ElvUI'}}

-- ElvUI's player fader has a "Health" rule (stay visible below full health), but it
-- skips the rule when UnitHealth is a Midnight secret value, so the frame fades out
-- anyway. When ElvUI fades the frame with that rule on and health is secret, apply
-- the same alpha through a step curve on UnitHealthPercent: below full health the
-- frame keeps ElvUI's visible alpha, at full health it keeps ElvUI's faded alpha.

function feature:GetAvailability()
    return not not (_G.ElvUI and type(hooksecurefunc) == 'function' and type(issecretvalue) == 'function'
        and type(UnitHealthPercent) == 'function' and C_CurveUtil and type(C_CurveUtil.CreateCurve) == 'function'
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step)
end

function feature:Curve(visible, faded)
    if not self.curve then
        self.curve = C_CurveUtil.CreateCurve()
        self.curve:SetType(Enum.LuaCurveType.Step)
    end
    self.curve:ClearPoints()
    self.curve:AddPoint(0, visible)
    self.curve:AddPoint(1, faded)
    return self.curve
end

function feature:OnAlpha(frame, alpha)
    if self.applying or not self.running or self.failed or issecretvalue(alpha) then return end
    local fader = frame.Fader
    if type(fader) ~= 'table' or not fader.Health or frame.isForced then return end
    local visible = tonumber(fader.MaxAlpha) or 1
    if type(alpha) ~= 'number' or alpha >= visible then return end
    -- Readable health: ElvUI's own rule already decided correctly.
    if not issecretvalue(UnitHealth('player')) then return end
    self.applying = true
    local ok, err = pcall(function()
        frame:SetAlpha(UnitHealthPercent('player', false, self:Curve(visible, alpha)))
    end)
    self.applying = false
    if ok then
        self.applied = true
    else
        self.failed = tostring(err)
        frame:SetAlpha(alpha)
    end
end

function feature:Attach()
    local frame = _G.ElvUF_Player
    if self.frame or type(frame) ~= 'table' or type(frame.Fader) ~= 'table'
        or (frame.IsForbidden and frame:IsForbidden()) then
        return
    end
    self.frame = frame
    hooksecurefunc(frame, 'SetAlpha', function(f, alpha) feature:OnAlpha(f, alpha) end)
    self:Refresh()
end

function feature:Refresh()
    local fader = self.frame and self.frame.Fader
    if fader and type(fader.ForceUpdate) == 'function' then pcall(fader.ForceUpdate, fader) end
end

local events = CreateFrame('Frame')
events:SetScript('OnEvent', function() feature:Attach() end)

function feature:Enable()
    self.running = true
    events:RegisterEvent('PLAYER_ENTERING_WORLD')
    self:Attach()
    self:Refresh()
end
function feature:Disable()
    self.running = false
    events:UnregisterAllEvents()
    -- ElvUI writes a plain alpha again when its current alpha is secret.
    if self.applied then self.applied = false; self:Refresh() end
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Keep player frame while hurt', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        "Makes ElvUI's Fader Health option work again: the player frame stays until health is full.")
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
