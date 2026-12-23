local _, Toolkit = ...
local Adapter = {}
Toolkit.OPieDelay = Adapter
local function public(value) return not (issecretvalue and issecretvalue(value)) end

local function ordinary(frame)
    return frame and type(frame.IsForbidden) == "function" and type(frame.IsProtected) == "function"
        and not frame:IsForbidden() and not frame:IsProtected()
end

local function has(frame, ...)
    for _, method in ipairs({...}) do
        if type(frame[method]) ~= "function" then return false end
    end
    return true
end

-- Find the parts of OPie this feature relies on by what they do, not by OPie's version:
-- 1. `proxy` and `main`, the two roots the ring is drawn on; `main` holds the pointer texture;
-- 2. `tip`, OPie's own tooltip;
-- 3. `core`, the one frame that is told when a ring opens, switches or closes.
-- Runs before any hook. A missing or ambiguous part returns nil and what the player reads.
local CHANGED = "This OPie version works differently: %s. The ring appears without a delay."
local function changed(part) return nil, CHANGED:format(part) end
function Adapter.Find()
    if not UIParent or not OPie or not OPie.HUM then return nil, "OPie has not started." end
    local proxy, tip = OPieVisualElementsProxy, OPie.HUM.NotGameTooltip
    if not ordinary(proxy) or proxy:GetParent() ~= UIParent then return changed("the ring frame was not found") end
    if not ordinary(tip) or not has(tip, "IsOwned", "SetOwner") then return changed("its tooltip was not found") end
    local pointer = GetFileIDFromPath("Interface\\AddOns\\OPie\\gfx\\pointer")
    local function isPointer(texture)
        if not public(texture) then return false end
        if type(texture) == "string" then
            return texture:gsub("\\", "/"):lower():gsub("%.tga$", "") == "interface/addons/opie/gfx/pointer"
        end
        return pointer ~= nil and texture == pointer
    end
    local mains, cores = {}, {}
    -- BadLizardError is a name only OPie uses, so another add-on's NotifyState never matches.
    -- The frame may be unnamed, hidden or reparented, and is only observed, never changed.
    local frame = EnumerateFrames()
    while frame do
        if not frame:IsForbidden() and has(frame, "NotifyState", "BadLizardError") then cores[#cores + 1] = frame end
        frame = EnumerateFrames(frame)
    end
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if ordinary(child) then
            for _, region in ipairs({ child:GetRegions() }) do
                if region:IsObjectType("Texture") and isPointer(region:GetTexture()) then
                    mains[#mains + 1] = child
                    break
                end
            end
        end
    end
    if #mains ~= 1 then return changed(("%d ring centers instead of one"):format(#mains)) end
    if #cores ~= 1 then return changed(("%d open/close signals instead of one"):format(#cores)) end
    return { main = mains[1], proxy = proxy, tip = tip, core = cores[1] }
end

function Adapter.Bind(view)
    local gate = { view = view, serial = 0, enabled = false, hidden = false, open = false, opacity = 1,
        alpha = { [view.main] = view.main:GetAlpha(), [view.proxy] = view.proxy:GetAlpha() } }
    gate.tipAlpha = view.tip:GetAlpha()
    local fadeDriver = CreateFrame("Frame")

    function gate:Write(frame, alpha)
        -- Do not attempt a protected mutation or catch/suppress a client error.
        if not ordinary(frame) then return end
        self.writing = true
        frame:SetAlpha(alpha)
        self.writing = false
    end

    function gate:Tooltip()
        if self.opacity < 1 and view.tip:IsOwned(view.proxy) then
            self.tipSuppressed = true
            self:Write(view.tip, self.tipAlpha * self.opacity)
        elseif self.tipSuppressed then
            self.tipSuppressed = false
            self:Write(view.tip, self.tipAlpha)
        end
    end

    function gate:Restore()
        for frame, alpha in pairs(self.alpha) do self:Write(frame, alpha * self.opacity) end
        self:Tooltip()
    end

    function gate:Reveal()
        self.hidden = false
        fadeDriver:SetScript("OnUpdate", nil)
        if self.delayMs == 0 or self.fadeMs == 0 then
            self.opacity = 1
            self:Restore()
            return
        end
        local started = GetTime()
        fadeDriver:SetScript("OnUpdate", function()
            self.opacity = math.min(1, (GetTime() - started) / (self.fadeMs / 1000))
            self:Restore()
            if self.opacity == 1 then fadeDriver:SetScript("OnUpdate", nil) end
        end)
        self:Restore()
    end

    function gate:RevealAfter(delay)
        self.serial = self.serial + 1
        local serial = self.serial
        C_Timer.After(delay, function()
            if self.enabled and self.open and serial == self.serial then
                self:Reveal()
            end
        end)
    end

    function gate:Start()
        self.serial = self.serial + 1
        fadeDriver:SetScript("OnUpdate", nil)
        self.open, self.openedAt = true, GetTime()
        self.hidden = self.delayMs > 0
        self.opacity = self.hidden and 0 or 1
        if self.hidden then
            self:Write(view.main, 0)
            self:Write(view.proxy, 0)
            self:Tooltip()
            self:RevealAfter(self.delayMs / 1000)
        else
            self:Restore()
        end
    end

    function gate:Configure(enabled, delayMs, fadeMs)
        self.serial = self.serial + 1 -- Invalidates callbacks even on disable/re-enable.
        fadeDriver:SetScript("OnUpdate", nil)
        self.enabled, self.delayMs, self.fadeMs = enabled, delayMs, fadeMs or 0
        if not enabled then
            self.hidden, self.opacity = false, 1
            self:Restore()
        elseif self.open then
            if self.hidden then
                local remaining = self.openedAt + delayMs / 1000 - GetTime()
                if remaining > 0 then self:RevealAfter(remaining)
                else self:Reveal() end
            else
                self.opacity = 1
                self:Restore()
            end
        elseif delayMs == 0 then
            self.hidden, self.opacity = false, 1
            self:Restore()
        end
    end

    for _, frame in ipairs({ view.main, view.proxy }) do
        hooksecurefunc(frame, "SetAlpha", function(_, alpha)
            if gate.writing then return end
            gate.alpha[frame] = alpha
            if gate.opacity < 1 then gate:Write(frame, alpha * gate.opacity) end
        end)
    end
    hooksecurefunc(view.tip, "SetAlpha", function(_, alpha)
        if gate.writing then return end
        gate.tipAlpha = alpha
        gate:Tooltip()
    end)
    for _, method in ipairs({ "Show", "SetOwner" }) do
        hooksecurefunc(view.tip, method, function() gate:Tooltip() end)
    end
    -- Read-only observer of the existing visual notification. No WrapScript,
    -- secure attributes, bindings, action selection or original function replacement.
    hooksecurefunc(view.core, "NotifyState", function(_, state)
        if state == "close" then
            fadeDriver:SetScript("OnUpdate", nil)
            gate.open = false
            gate.serial = gate.serial + 1
            -- Keep a cancelled, still-hidden ring hidden throughout native fade-out.
        elseif state == "open" then
            if gate.enabled then gate:Start()
            else gate.open, gate.openedAt = true, GetTime() end
        elseif gate.enabled and state == "switch" and not gate.open then
            gate:Start()
        end -- A nested switch preserves an existing deadline or visible ring.
    end)
    return gate
end
