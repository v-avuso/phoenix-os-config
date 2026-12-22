local _, Toolkit = ...
local Dialogue = {}
Toolkit.DialogueTooltip = Dialogue
local Adapter = {}; Adapter.__index = Adapter
local required = { "ProcessInfo", "ProcessTooltipData", "ShowItemComparison", "DisplayModel", "ShowHotkey", "GetHyperlink", "SetQuestItem" }
-- Used once the renderer is found. Releases may change; missing names keep native tooltips.
local capabilities = { "GetItemID", "AddComparisonItems", "ProcessItemExternal" }
local baseMethods = { "UpdatePixel", "HideHotkey", "GetLeftLineText", "NumLines", "ClearLines", "SetFrameAlpha", "Show", "Hide", "Layout",
    "LoadTheme", "LayoutNextUpdate", "SetOwner", "SetLineFont", "SetLineAlignment", "AcquireFontString", "AddText", "AddIcon",
    "AddLeftLine", "AddRightLine", "AddBlankLine", "ProcessTooltipDataLines" }
local function public(value) return not (issecretvalue and issecretvalue(value)) end
local function accessible(value) return public(value) and (not canaccessallvalues or canaccessallvalues(value)) end
local function safe(frame)
    return frame and not frame:IsForbidden() and not frame:IsProtected()
        and not (frame.IsAnchoringSecret and frame:IsAnchoringSecret())
end

local function callable(value) return public(value) and type(value) == "function" end
-- Report an error of the other add-on once, with its stack, and carry on natively.
local function try(action)
    return xpcall(action, function(message) geterrorhandler()(message); return message end)
end

function Dialogue.Find(version)
    if not version then return nil, "Dialogue UI is not loaded" end
    local found
    local frame = EnumerateFrames()
    while frame do
        if safe(frame) then
            local matches = true
            for _, name in ipairs(required) do
                if not callable(frame[name]) then matches = false; break end
            end
            if matches then
                if found then return nil, "ambiguous renderer" end
                found = frame
            end
        end
        frame = EnumerateFrames(frame)
    end
    if not found then return nil, "renderer not found" end
    for _, names in ipairs({ capabilities, baseMethods }) do
        for _, name in ipairs(names) do
            if not callable(found[name]) then
                return nil, "Dialogue UI " .. tostring(version) .. " has no " .. name
            end
        end
    end
    -- Dialogue UI drops both setup functions after its own first tooltip.
    if Dialogue.base == nil and callable(found.Init) and callable(found.InitFrame) then
        Dialogue.base = { InitFrame = found.InitFrame }
        for _, name in ipairs(baseMethods) do Dialogue.base[name] = found[name] end
        -- These functions and their model callbacks use self, unlike the
        -- singleton comparison/event closures. Keep upstream code in place.
        Dialogue.preview = {Init=found.Init, DisplayModel=found.DisplayModel,
            GetItemID=found.GetItemID, GetHyperlink=found.GetHyperlink}
    end
    return found
end

-- Borrow only self-based base-renderer methods. Private singleton event,
-- comparison and hotkey closures are deliberately not cloned.
local function buildBody()
    local view = CreateFrame("Frame")
    view.ShowFrame, view.HideFrame = view.Show, view.Hide
    for name, method in pairs(Dialogue.base) do view[name] = method end
    view:SetIgnoreParentScale(true); view:SetIgnoreParentAlpha(true)
    view:SetFrameStrata("TOOLTIP"); view:SetClampedToScreen(true)
    view:ClearLines()
    local preview = Dialogue.preview
    view.GetItemID, view.GetHyperlink = preview.GetItemID, preview.GetHyperlink
    preview.Init(view)
    -- Isolate this toolkit-owned model from other UI model depth buffers.
    -- Set once: toggling framebuffers off can leave an existing model blank.
    if view.PreviewModel.Model1.SetIsFrameBuffer then view.PreviewModel.Model1:SetIsFrameBuffer(true) end
    view.DisplayModel = function(self)
        if self.previewAllowed == false then
            self.usePreviewModel = false; self.PreviewFrame:Hide()
        elseif self.reusePreview then
            self.usePreviewModel = true; self.PreviewFrame:Show()
        elseif self.creaturePreview then Toolkit.CreaturePreview.Display(self, self.creaturePreview)
        else preview.DisplayModel(self) end
    end
    return view
end

function Dialogue.CreateBody()
    if not Dialogue.base then return end
    local ok, view = Dialogue.TryBody(buildBody)
    if ok then return view end
end

-- After an error no body is drawn again until the next reload.
function Dialogue.TryBody(action)
    local ok, result = try(action)
    if not ok then Dialogue.base = false end
    return ok, result
end

-- Mirror public rendered text, including other add-ons' additions, rather than
-- asking Dialogue UI to obtain a fresh body that omits native post-processors.
function Dialogue.Snapshot(source, data, link, limit)
    if not safe(source) or not data or not accessible(data) or type(data.lines) ~= "table"
        or not accessible(data.lines) or not source.GetLeftLine or not source.GetRightLine then return end
    local lines, signature, indices = {}, { link }, {}
    local count = source:NumLines()
    if not public(count) or count == 0 then return end
    if limit then count = math.min(count,limit) end
    for i = 1, count do
        local row = { wrapText = true }
        for _, side in ipairs({ "Left", "Right" }) do
            local font = source["Get" .. side .. "Line"](source, i)
            if font then
                local shown = font:IsShown()
                if not public(shown) then return end
                if shown then
                    local text = font:GetText()
                    if not public(text) then return end
                    if text then
                        local r, g, b, a = font:GetTextColor()
                        if not public(r) or not public(g) or not public(b) or not public(a) then return end
                        local key = side == "Left" and "left" or "right"
                        row[key .. "Text"], row[key .. "Color"] = text, CreateColor(r, g, b, a)
                    end
                end
            end
        end
        if row.leftText or row.rightText then
            row.leftText = row.leftText or " "
            lines[#lines + 1] = row
            indices[i] = #lines
        end
    end
    -- Native processing supplies semantic lineIndex values: preserve coin rows
    -- without parsing localized sell-price text or guessing which row it occupies.
    for _, original in ipairs(data.lines) do
        if not accessible(original) then return end
        local index, price = original.lineIndex, original.price
        if not public(index) or not public(price) then return end
        if price and price > 0 and index and indices[index] then lines[indices[index]].price = price end
    end
    for _, row in ipairs(lines) do
        local r, g, b, rr, rg, rb
        if row.leftColor then r, g, b = row.leftColor:GetRGB() end
        if row.rightColor then rr, rg, rb = row.rightColor:GetRGB() end
        for _, value in ipairs({ row.leftText, row.rightText or "", r or 1, g or 1, b or 1,
            rr or 1, rg or 1, rb or 1, row.price or 0 }) do signature[#signature + 1] = tostring(value) end
    end
    return { type = Enum.TooltipDataType.Item, hyperlink = link, guid = data.guid, overrideItemLevel = data.overrideItemLevel,
        dataInstanceID = data.dataInstanceID, isItem = true, lines = lines }, table.concat(signature, "\0")
end

function Dialogue.New()
    return setmetatable({ attachments = Toolkit.TooltipAttachments and Toolkit.TooltipAttachments.New(), watched = {}, pending = {}, renders = 0, reuses = 0, releases = 0 }, Adapter)
end

function Adapter:Sample(lease)
    if self.lease ~= lease then return end
    local function read(frame, method)
        if not safe(frame) or not frame[method] then return "n/a" end
        local value = frame[method](frame)
        return public(value) and tostring(value) or "restricted"
    end
    self.sample = "source shown=" .. read(lease.source, "IsShown") .. " alpha=" .. read(lease.source, "GetAlpha")
        .. "; renderer shown=" .. read(self.renderer, "IsShown") .. " alpha=" .. read(self.renderer, "GetAlpha")
        .. " effective=" .. read(self.renderer, "GetEffectiveAlpha")
        .. "; preview shown=" .. read(self.renderer and self.renderer.PreviewFrame, "IsShown")
end

function Adapter:RestorePending(source)
    local alpha = self.pending[source]
    if alpha and safe(source) then
        local current = source:GetAlpha()
        if not public(current) then return end
        self.pending[source] = nil
        if current == 0 then source:SetAlpha(alpha) end
    end
end

function Adapter:Mask()
    local lease = self.lease
    if not lease or not safe(lease.source) then return false end
    local alpha = lease.source:GetAlpha()
    if not public(alpha) then self:Release(true, "native alpha restricted"); return false end
    if alpha ~= 0 then
        lease.alpha = alpha
        self.writing = true; lease.source:SetAlpha(0); self.writing = false
    end
    return true
end

function Adapter:Release(skipNativeRestore, reason)
    local lease = self.lease
    if not lease then return end
    self:Sample(lease)
    self.releases, self.lastRelease = self.releases + 1, reason or "released"
    self.lease = nil
    if self.attachments then self.attachments:Release() end
    if not skipNativeRestore then
        if safe(lease.source) then
            self.writing = true; lease.source:SetAlpha(lease.alpha); self.writing = false
        else self.pending[lease.source] = lease.alpha end
    end
    if safe(self.renderer) and public(self.renderer.owner) and public(self.renderer:GetHyperlink())
        and self.renderer.owner == lease.owner and self.renderer:GetHyperlink() == lease.link then
        self.writing = true; self.renderer:Hide(); self.writing = false
    end
end

-- Keep native tooltips until the next reload.
function Adapter:Fail(message)
    self.writing, self.rendering, self.refreshModel = false, false, false
    self:Release(false, "renderer failed")
    if safe(self.renderer) then self.writing = true; self.renderer:Hide(); self.writing = false end
    self.renderer, self.reason = nil, "Dialogue UI " .. tostring(self.version) .. " failed: " .. tostring(message)
end

function Adapter:Bind()
    local version = C_AddOns.IsAddOnLoaded("DialogueUI") and C_AddOns.GetAddOnMetadata("DialogueUI", "Version") or false
    if self.checked and self.version == version then return self.renderer end
    self:Release()
    self.checked, self.version = true, version
    local renderer, reason = Dialogue.Find(version)
    self.renderer, self.reason = renderer, reason
    if not renderer then return end
    local ok, message = try(function() self:Attach(renderer) end)
    if not ok then self:Fail(message) end
    return self.renderer
end

function Adapter:Attach(renderer)
    -- Dialogue UI's Show always dresses the model again, even for a text-only refresh.
    -- Reuse only our same-item preview; upstream/quest calls retain the original path.
    local displayModel = renderer.DisplayModel
    renderer.DisplayModel = function(view, ...)
        local lease = self.lease
        if self.rendering and not self.refreshModel and lease and lease.preview
            and view.owner == lease.owner and view:GetHyperlink() == lease.link
            and view.PreviewModel and not view.PreviewModel.hasModel then
            view.usePreviewModel = true
            view.PreviewFrame:Show()
            return
        end
        return displayModel(view, ...)
    end
    local showComparison = renderer.ShowItemComparison
    renderer.ShowItemComparison = function(view, ...)
        local link = view:GetHyperlink()
        if self.rendering then
            for slot = 1,19 do
                local equipped = GetInventoryItemLink("player",slot)
                if public(equipped) and equipped == link then return end
            end
        end
        local policy = Toolkit.ComparisonVisibility
        if not policy or not policy:IsManaged() then return showComparison(view, ...) end
        view:HideHotkey()
        if policy:HidesHovered() then return end
        local data, link = view.tooltipData, view:GetHyperlink()
        if not data or not accessible(data) or not public(link) then return end
        local candidate = TooltipComparisonManager:CreateComparisonItem(data)
        local info = candidate and C_TooltipComparison.GetItemComparisonInfo(candidate)
        if info and accessible(info) and info.method == Enum.TooltipComparisonMethod.Single then
            view:AddComparisonItems(true, candidate, link, info.item)
            for _, item in ipairs(info.additionalItems or {}) do view:AddComparisonItems(true, candidate, link, item) end
        else
            for _, group in ipairs(Toolkit.ItemComparison.Groups(data)) do
                view:AddBlankLine()
                view:AddLeftLine("Replace " .. group.equipped, 1, 0.82, 0, true)
                for _, row in ipairs(group.rows) do view:AddLeftLine(row, 1, 1, 1, true) end
            end
        end
        view:ProcessItemExternal(link)
    end
    hooksecurefunc(renderer, "SetOwner", function()
        if self.lease and not self.writing then self:Release(false, "Dialogue UI owner changed") end
    end)
    renderer:HookScript("OnHide", function() if not self.writing then self:Release(false, "Dialogue UI hidden") end end)
    hooksecurefunc(renderer, "ProcessTooltipData", function()
        if self.rendering or (self.lease and renderer.owner == self.lease.owner) then
            -- The still-active native tooltip owns data updates and annotation refresh.
            renderer:UnregisterEvent("TOOLTIP_DATA_UPDATE")
        end
    end)
    hooksecurefunc(renderer, "Layout", function() if self.lease then self:Place() end end)
    if TooltipComparisonManager and TooltipComparisonManager.AnchorShoppingTooltips then
        hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", function() if self.lease then self:Place() end end)
    end
    if DialogueUIAPI and DialogueUIAPI.AddItemTooltipProcessorExternal then
        DialogueUIAPI.AddItemTooltipProcessorExternal(function(actual)
            if actual ~= renderer then self.reason = "renderer identity changed"; self:Release() end
        end)
    end
end

function Adapter:Place()
    local lease = self.lease
    if not lease or not safe(lease.source) or not safe(self.renderer) then return end
    local source, anchor = lease.source, "TOPLEFT"
    local left, right = source:GetLeft(), source:GetRight()
    if not public(left) or not public(right) then self:Release(); return end
    for _, comparison in ipairs(source.shoppingTooltips or {}) do
        if safe(comparison) and comparison:IsShown() then
            local edge = comparison:GetLeft()
            if not public(edge) then self:Release(); return end
            if edge and right and edge >= right - 1 then anchor = "TOPRIGHT" end
        end
    end
    self.renderer:ClearAllPoints()
    self.renderer:SetPoint(anchor, source, anchor, 0, 0)
end

-- Refresh through Blizzard's existing data pipeline after all modifier listeners
-- (including annotation cache invalidators) have received the event.
function Adapter:ModifierChanged()
    local lease=self.lease
    if not lease or self.modifierQueued then return end
    self.modifierQueued=true
    C_Timer.After(0,function()
        self.modifierQueued=false
        local current=self.lease
        local source=lease.source
        if not current or current.source~=source or current.owner~=lease.owner or not safe(source) then return end
        local shown,owner=source:IsShown(),source:GetOwner()
        if not public(shown) or not shown or not public(owner) or owner~=lease.owner then return end
        if source.RebuildFromTooltipInfo then source:RebuildFromTooltipInfo() end
    end)
end

function Adapter:Watch(source)
    if self.watched[source] then return end
    self.watched[source] = true
    local function scheduleRelease()
        local lease = self.lease
        if lease and lease.source == source then
            local serial = self.serial
            C_Timer.After(0, function()
                if self.lease == lease and self.serial == serial then self:Release(false, "native clear without render") end
            end)
        end
    end
    source:HookScript("OnHide", scheduleRelease)
    source:HookScript("OnTooltipCleared", scheduleRelease)
    source:HookScript("OnSizeChanged", function() if self.lease and self.lease.source == source then self:Place() end end)
    hooksecurefunc(source, "SetAlpha", function(_, alpha)
        if not self.writing then self.pending[source] = nil end -- A new writer owns its intent.
        if not self.writing and self.lease and self.lease.source == source then
            if not public(alpha) or not safe(source) then self:Release(true); return end
            self.lease.alpha = alpha
            self.writing = true; source:SetAlpha(0); self.writing = false
            -- Native alpha is intentionally masked. Its fade/reset values must
            -- never drive the replacement's opacity or restart its animation.
        end
    end)
    -- Every Show refresh is observable, including Show on an already-visible tooltip.
    local function refresh()
        local shown=safe(source) and source:IsShown()
        if not public(shown) or not shown then return end
        local data = safe(source) and source.GetPrimaryTooltipData and source:GetPrimaryTooltipData()
        if self.request then self.request(source, data) end
        if self.attachments and self.lease and self.lease.source==source then
            self.attachments:Follow(source,self.renderer)
        end
    end
    local queued=false
    local function annotationChanged()
        if queued or not self.lease or self.lease.source~=source then return end
        queued=true
        C_Timer.After(0,function()
            queued=false
            -- Show may replace the lease while another provider is still adding
            -- rows this frame. Read current data rather than discard that update.
            if self.lease and self.lease.source==source then refresh() end
        end)
    end
    for _,method in ipairs({"AddLine","AddDoubleLine"}) do
        if source[method] then hooksecurefunc(source,method,annotationChanged) end
    end
    source:HookScript("OnShow", refresh)
    hooksecurefunc(source, "Show", refresh)
    hooksecurefunc(source, "SetShown", function(_, shown)
        if not public(shown) then self:Release(true, "native visibility restricted")
        elseif shown then refresh()
        elseif self.lease and self.lease.source == source then scheduleRelease() end
    end)
end

function Adapter:Show(source, data, link, force)
    self:RestorePending(source)
    local renderer = self:Bind()
    if not renderer or not safe(source) or not safe(renderer) or source ~= GameTooltip then
        if self.lease and self.lease.source == source then self:Release() end
        return false
    end
    -- The first client trial uses upstream's single-slot comparison path.
    -- Do not inherit its incomplete combined-weapon arithmetic or self comparisons.
    local selfItem = false
    for slot = 1, 19 do
        local equipped = GetInventoryItemLink("player", slot)
        if public(equipped) and equipped == link then selfItem = true end
        if not public(equipped) then
            self.status = "equipped/restricted item: native fallback"; self:Release(); return false
        end
    end
    if self.lease and self.lease.selfItem ~= selfItem then force = true end
    if data.overrideItemLevel ~= nil then
        self.status = "override item level: native fallback"; self:Release(); return false
    end
    local info = C_TooltipComparison.GetItemComparisonInfo(Toolkit.ItemComparison.Candidate(data))
    if info and (not accessible(info) or info.method ~= Enum.TooltipComparisonMethod.Single) then
        self.status = "combined/paired comparison: native fallback"; self:Release(); return false
    end
    local owner = source:GetOwner()
    if not public(owner) or not owner or owner:IsForbidden() then self:Release(); return false end
    local currentOwner, currentLink = renderer.owner, renderer:GetHyperlink()
    if not public(currentOwner) or not public(currentLink) then self:Release(); return false end
    local ours = self.lease and currentOwner == self.lease.owner and currentLink == self.lease.link
    if renderer:IsShown() and not ours then self.status = "Dialogue UI tooltip busy"; return false end
    local snapshot, signature = Dialogue.Snapshot(source, data, link)
    if not snapshot then self.status = "native body inaccessible or unsupported"; self:Release(); return false end
    self.serial = (self.serial or 0) + 1
    if ours and self.lease.owner == owner and self.lease.signature == signature and not force then
        self.reuses = self.reuses + 1
        self.status = "unchanged hover"; self:Place(); return self:Mask()
    end
    self:Watch(source)
    local alpha = self.lease and self.lease.source == source and self.lease.alpha or source:GetAlpha()
    if not public(alpha) then self:Release(); return false end
    self.writing = true
    local ok, rendered = try(function()
        renderer:SetOwner(owner, "ANCHOR_NONE")
        self.rendering = true
        self.refreshModel = force
        renderer:ClearLines()
        local processed = renderer:ProcessTooltipData(snapshot)
        if processed then renderer:Show(true) end -- Global hover is immediate; quest delay is unchanged.
        return processed
    end)
    if not ok then self:Fail(rendered); return false end
    self.rendering, self.writing, self.refreshModel = false, false, false
    if not rendered or not renderer:IsShown() then self:Release(); return false end
    self.lease = { source = source, owner = owner, link = link, alpha = alpha, signature = signature, data = data,
        preview = renderer.usePreviewModel, selfItem = selfItem }
    self:Place()
    if not self.lease then return false end
    if not self:Mask() then return false end
    self.renders = self.renders + 1
    local lease = self.lease
    self:Sample(lease)
    C_Timer.After(0.35, function() self:Sample(lease) end)
    if self.attachments then self.attachments:Follow(source,renderer) end
    self.status = "native body rendered by Dialogue UI"
    return true
end
