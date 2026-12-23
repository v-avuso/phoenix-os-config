local _, Toolkit = ...
local feature = {id = 'elvuiSmoothFades', overrides = 'ElvUI', section = 'Fades', optionsTab = 'Overrides',
    defaults = {enabled = true}, requires = {{'ElvUI', 'ElvUI'}}}

-- ElvUI steps every fade (unit frame fader, mouseover bars...) from one private
-- manager frame that only updates every 0.05 s, so fades run at about 20 fps. Its
-- step already adds the real frame time, so a zero delay animates every frame with
-- the same duration. The manager is found by its public OnUpdate handler while a
-- fade runs; if ElvUI changes that, nothing is altered.
local SMOOTH = 0

function feature:GetAvailability()
    local E = _G.ElvUI and _G.ElvUI[1]
    return not not (E and type(E.UIFrameFade) == 'function' and type(E.UIFrameFade_OnUpdate) == 'function'
        and type(EnumerateFrames) == 'function' and type(hooksecurefunc) == 'function')
end

function feature:FindManager(E)
    local frame = EnumerateFrames()
    while frame do
        if not (frame.IsForbidden and frame:IsForbidden()) then
            local ok, script = pcall(frame.GetScript, frame, 'OnUpdate')
            if ok and script == E.UIFrameFade_OnUpdate and type(frame.delay) == 'number' then
                return frame
            end
        end
        frame = EnumerateFrames(frame)
    end
end

function feature:Apply()
    local manager = self.manager
    if not manager then return end
    if self.running then
        if not self.original then self.original = manager.delay end
        manager.delay = SMOOTH
    elseif self.original then
        manager.delay = self.original
        self.original = nil
    end
end

function feature:Enable()
    self.running = true
    local E = _G.ElvUI[1]
    if not self.hooked then
        self.hooked = true
        -- The manager has its OnUpdate only while a fade runs; look it up once then.
        hooksecurefunc(E, 'UIFrameFade', function()
            if feature.running and not feature.manager and not feature.searched then
                feature.searched = true
                feature.manager = feature:FindManager(E)
                feature:Apply()
            end
        end)
    end
    self:Apply()
end
function feature:Disable()
    self.running = false
    self:Apply()
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Smooth ElvUI fades', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        'Animate ElvUI fades every frame instead of about 20 times a second.')
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
