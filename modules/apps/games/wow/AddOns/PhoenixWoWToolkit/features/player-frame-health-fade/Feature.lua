local _, Toolkit = ...
local feature = {id = 'playerFrameHealthFade', overrides = 'ElvUI', section = 'Unit frames', defaults = {enabled = true},
    requires = {{'ElvUI', 'ElvUI'}}}

-- ElvUI's player fader has a "Health" rule (stay visible below full health), but it
-- skips the rule when UnitHealth is a Midnight secret value, so the frame fades out
-- anyway. While ElvUI fades the frame with that rule on and health is secret, only
-- the health bar gets a secret alpha: it ignores the frame's alpha and follows a step
-- curve on UnitHealthPercent (visible below full health, the frame's current fade
-- value at full health). The frame itself keeps ElvUI's plain alpha, so its fade
-- animation, portrait and attached frames (ToxiUI's Cooldown Manager) are untouched.

function feature:GetAvailability()
    return not not (_G.ElvUI and type(hooksecurefunc) == 'function' and type(issecretvalue) == 'function'
        and type(UnitHealthPercent) == 'function' and C_CurveUtil and type(C_CurveUtil.CreateCurve) == 'function'
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step)
end

function feature:Curve(hurt, full)
    if not self.curve then
        self.curve = C_CurveUtil.CreateCurve()
        self.curve:SetType(Enum.LuaCurveType.Step)
    end
    self.curve:ClearPoints()
    self.curve:AddPoint(0, hurt)
    self.curve:AddPoint(1, full)
    return UnitHealthPercent('player', false, self.curve)
end

function feature:Release()
    local bar, saved = self.bar, self.saved
    if not bar or not saved then return end
    bar:SetIgnoreParentAlpha(saved.ignore)
    bar:SetAlpha(saved.alpha)
    self.saved = nil
end

function feature:OnAlpha(frame, alpha)
    if not self.running or self.failed or issecretvalue(alpha) then return end
    local fader, bar = frame.Fader, frame.Health
    local visible = type(fader) == 'table' and tonumber(fader.MaxAlpha) or 1
    -- Visible frame or readable health: ElvUI's own rules already decided.
    if type(fader) ~= 'table' or not fader.Health or frame.isForced or type(alpha) ~= 'number'
        or alpha >= visible or type(bar) ~= 'table' or type(bar.SetIgnoreParentAlpha) ~= 'function'
        or not issecretvalue(UnitHealth('player')) then
        self:Release()
        return
    end
    local ok, err = pcall(function()
        if not self.saved then
            local own = bar:GetAlpha()
            self.bar = bar
            self.saved = {ignore = bar:IsIgnoringParentAlpha(), alpha = issecretvalue(own) and 1 or own}
            bar:SetIgnoreParentAlpha(true)
        end
        bar:SetAlpha(self:Curve(visible * self.saved.alpha, alpha * self.saved.alpha))
    end)
    if not ok then
        self.failed = tostring(err)
        self:Release()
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

-- ElvUI does not write the frame alpha again when health changes while faded, so
-- re-evaluate the curve on health events.
local events = CreateFrame('Frame')
events:SetScript('OnEvent', function(_, event)
    if event == 'PLAYER_ENTERING_WORLD' then
        feature:Attach()
    elseif feature.frame then
        feature:OnAlpha(feature.frame, feature.frame:GetAlpha())
    end
end)

function feature:Enable()
    self.running = true
    events:RegisterEvent('PLAYER_ENTERING_WORLD')
    events:RegisterUnitEvent('UNIT_HEALTH', 'player')
    events:RegisterUnitEvent('UNIT_MAXHEALTH', 'player')
    self:Attach()
    self:Refresh()
end
function feature:Disable()
    self.running = false
    events:UnregisterAllEvents()
    self:Release()
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Keep health bar while hurt', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        "Makes ElvUI's Fader Health option work again: your health bar stays until health is full.")
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
