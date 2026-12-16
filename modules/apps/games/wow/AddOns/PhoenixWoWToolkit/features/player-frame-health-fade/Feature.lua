local _, Toolkit = ...
local feature = {id = 'playerFrameHealthFade', section = 'Unit frames', defaults = {enabled = true},
    dependencies = {'ElvUI'}}

-- ElvUI's player fader has a "Health" rule (stay visible below full health), but it
-- skips the rule when UnitHealth is a Midnight secret value, so the frame fades out
-- anyway. When ElvUI fades the frame with that rule on and health is secret, apply
-- the same alpha through a step curve on UnitHealthPercent: below full health the
-- frame keeps ElvUI's visible alpha, at full health it keeps ElvUI's faded alpha.
--
-- ToxiUI fades Blizzard's Cooldown Manager by parenting it to this frame. Those
-- attached viewers get the inverse curve, so they keep exactly the fade they would
-- have had without this feature: only the unit frame stays visible while hurt.
local ATTACHED = {'EssentialCooldownViewer', 'UtilityCooldownViewer',
    'BuffIconCooldownViewer', 'BuffBarCooldownViewer'}

function feature:GetAvailability()
    return not not (_G.ElvUI and type(hooksecurefunc) == 'function' and type(issecretvalue) == 'function'
        and type(UnitHealthPercent) == 'function' and C_CurveUtil and type(C_CurveUtil.CreateCurve) == 'function'
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step)
end

-- Step curve over health fraction: `hurt` below 100%, `full` at 100%.
local curves = {}
local function curve(key, hurt, full)
    local c = curves[key]
    if not c then
        c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        curves[key] = c
    end
    c:ClearPoints()
    c:AddPoint(0, hurt)
    c:AddPoint(1, full)
    return UnitHealthPercent('player', false, c)
end

-- Attached viewers: remember their own (plain) alpha so it can be restored, and
-- follow writes from their owners while compensated.
feature.base = {}
function feature:Attached()
    local list = {}
    for _, name in ipairs(ATTACHED) do
        local viewer = _G[name]
        if type(viewer) == 'table' and viewer.GetParent and viewer:GetParent() == self.frame
            and not (viewer.IsForbidden and viewer:IsForbidden()) then
            list[#list + 1] = viewer
            if not self.hookedViewers[viewer] then
                self.hookedViewers[viewer] = true
                hooksecurefunc(viewer, 'SetAlpha', function(v, alpha) feature:OnViewerAlpha(v, alpha) end)
            end
        end
    end
    return list
end

function feature:OnViewerAlpha(viewer, alpha)
    if self.applying or issecretvalue(alpha) or not self.base[viewer] then return end
    self.base[viewer] = alpha
    self:Compensate(viewer)
end

function feature:Compensate(viewer)
    local base, state = self.base[viewer], self.state
    if not base or not state then return end
    -- Effective = frame * viewer. Hurt: frame = visible, so viewer = faded*base/visible.
    -- Full: frame = faded, so viewer = base.
    self.applying = true
    viewer:SetAlpha(curve(viewer, state.faded * base / state.visible, base))
    self.applying = false
end

function feature:Release()
    for viewer, base in pairs(self.base) do
        self.applying = true
        viewer:SetAlpha(base)
        self.applying = false
        self.base[viewer] = nil
    end
    self.state = nil
end

function feature:OnAlpha(frame, alpha)
    if self.applying or not self.running or self.failed or issecretvalue(alpha) then return end
    local fader = frame.Fader
    local visible = type(fader) == 'table' and tonumber(fader.MaxAlpha) or 1
    -- Readable health or a visible frame: ElvUI's own rules already decided.
    if type(fader) ~= 'table' or not fader.Health or frame.isForced or type(alpha) ~= 'number'
        or alpha >= visible or visible <= 0 or not issecretvalue(UnitHealth('player')) then
        if self.state then self:Release() end
        return
    end
    local ok, err = pcall(function()
        self.state = {visible = visible, faded = alpha}
        self.applying = true
        frame:SetAlpha(curve(frame, visible, alpha))
        self.applying = false
        for _, viewer in ipairs(self:Attached()) do
            if not self.base[viewer] then
                local own = viewer:GetAlpha()
                self.base[viewer] = issecretvalue(own) and 1 or own
            end
            self:Compensate(viewer)
        end
    end)
    self.applying = false
    if not ok then
        self.failed = tostring(err)
        self:Release()
        frame:SetAlpha(alpha)
    end
end

function feature:Attach()
    local frame = _G.ElvUF_Player
    if self.frame or type(frame) ~= 'table' or type(frame.Fader) ~= 'table'
        or (frame.IsForbidden and frame:IsForbidden()) then
        return
    end
    self.frame, self.hookedViewers = frame, {}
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
    if self.state then self:Release(); self:Refresh() end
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
