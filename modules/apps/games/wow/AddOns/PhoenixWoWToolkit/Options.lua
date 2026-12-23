local _, Toolkit = ...
Toolkit.Options = {}
-- Pages: the toolkit's own features, then one page per add-on (or Blizzard UI)
-- whose behavior the toolkit changes, so the scope of each override is visible.
local OVERRIDES = "Overrides"
local tabs = {"Tooltip", "Combat", OVERRIDES}
local labels = {[OVERRIDES] = "Add-on overrides"}
-- Older registrations used General/Extensions; both were override pages.
local aliases = {General = OVERRIDES, Extensions = OVERRIDES}

local function featureTab(feature)
    local tab = aliases[feature.optionsTab] or feature.optionsTab
    for _, name in ipairs(tabs) do if tab == name then return name end end
    return OVERRIDES
end
-- Page key, top tab and override sub-tab (`overrides`, else the section name).
local function pageKey(feature)
    local tab = featureTab(feature)
    if tab ~= OVERRIDES then return tab, tab end
    local sub = feature.overrides or feature.section or feature.id
    return tab .. ":" .. sub, tab, sub
end

function Toolkit.Options.Text(panel, text, y, font)
    local label = panel:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", 16, y)
    label:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    return label
end

function Toolkit.Options.Checkbox(panel, text, y, settings, key, onChanged, description)
    local checkbox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    checkbox:SetPoint("TOPLEFT", 12, y)
    checkbox.Text:SetText(text)
    checkbox.Text:SetFontObject("GameFontHighlight")
    checkbox:SetChecked(settings[key])
    if description then
        local label = checkbox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", checkbox, "BOTTOMLEFT", 34, 2)
        label:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetText(description)
    end
    checkbox:SetScript("OnClick", function(self)
        settings[key] = self:GetChecked()
        onChanged()
    end)
    return checkbox
end

local function explain(tooltip, reason)
    GameTooltip_SetTitle(tooltip, "Not available")
    GameTooltip_AddNormalLine(tooltip, reason)
end

-- Grey out a frame, block its controls and explain why on hover; nil undoes it.
-- `extra` widens the hover area to the right, for the label beside a checkbox.
local covers = setmetatable({}, {__mode = "k"})
function Toolkit.Options.Block(frame, reason, extra)
    local cover = covers[frame]
    if not cover then
        if not reason then return end
        cover = CreateFrame("Frame", nil, frame)
        cover:SetPoint("TOPLEFT")
        cover:SetPoint("BOTTOMRIGHT", extra or 0, 0)
        cover:SetFrameLevel(frame:GetFrameLevel() + 50)
        cover:EnableMouse(true)
        cover:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            explain(GameTooltip, self.reason)
            GameTooltip:Show()
        end)
        cover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        covers[frame] = cover
    end
    cover.reason = reason
    cover:SetShown(reason ~= nil)
    frame:SetAlpha(reason and 0.4 or 1)
end

-- A menu choice that is greyed out, with the reason on hover, while `reason` is set.
function Toolkit.Options.Radio(menu, text, isSelected, select, data, reason)
    local radio = menu:CreateRadio(text, isSelected, select, data)
    if reason then
        radio:SetEnabled(false)
        radio:SetTooltip(function(tooltip) explain(tooltip, reason) end)
    end
    return radio
end

local function selectButton(button, selected)
    if button then (selected and PanelTemplates_SelectTab or PanelTemplates_DeselectTab)(button) end
end

-- `name` is a top tab; `sub` picks an override page (default: last used, else first).
function Toolkit:SelectOptionsTab(name, sub)
    name = aliases[name] or name
    self.selectedOptionsTab = name
    local subs = self.overrideTabs or {}
    if name == OVERRIDES then
        if not (sub and self.contents[OVERRIDES .. ":" .. sub]) then
            local last = self.selectedOverride
            sub = last and self.contents[OVERRIDES .. ":" .. last] and last or subs[1]
        end
        self.selectedOverride = sub
    end
    local key = name == OVERRIDES and sub and (OVERRIDES .. ":" .. sub) or name
    if not self.contents[key] then key = name end
    for page, content in pairs(self.contents) do content:SetShown(page == key) end
    for tab, button in pairs(self.tabButtons or {}) do selectButton(button, tab == name) end
    for page, button in pairs(self.subTabButtons or {}) do
        button:SetShown(name == OVERRIDES)
        selectButton(button, name == OVERRIDES and page == self.selectedOverride)
    end
    -- Re-anchoring TOPLEFT replaces the earlier TOPLEFT point.
    self.scroll:SetPoint("TOPLEFT", 0, name == OVERRIDES and #subs > 0 and -112 or -80)
    self.content = self.contents[key]
    self.scroll:SetScrollChild(self.content)
    self.scroll:SetVerticalScroll(0)
end

function Toolkit:BuildSubTabs()
    for _, button in pairs(self.subTabButtons or {}) do button:Hide() end
    self.subTabButtons = {}
    for index, name in ipairs(self.overrideTabs) do
        local button = CreateFrame("Button", nil, self.panel, "PanelTabButtonTemplate")
        button:SetPoint("TOPLEFT", 16 + (index-1)*110, -78)
        button:SetText(name)
        PanelTemplates_TabResize(button, 12)
        button:SetScript("OnEnter", nil)
        button:SetScript("OnLeave", nil)
        button:SetScript("OnClick", function() self:SelectOptionsTab(OVERRIDES, name) end)
        self.subTabButtons[name] = button
    end
end

function Toolkit:BuildOptions()
    for _, content in pairs(self.contents or {}) do content:Hide() end
    self.contents, self.overrideTabs = {}, {}
    local pages, order = {}, {}
    for _, tab in ipairs(tabs) do pages[tab] = {sections = {}, order = {}}; order[#order + 1] = tab end
    for _, feature in ipairs(self.features) do
        local key, _, sub = pageKey(feature)
        if not pages[key] then
            pages[key] = {sections = {}, order = {}, sub = sub}
            order[#order + 1] = key
            self.overrideTabs[#self.overrideTabs + 1] = sub
        end
        local page, section = pages[key], feature.section or feature.id
        if not page.sections[section] then page.sections[section] = {}; page.order[#page.order + 1] = section end
        table.insert(page.sections[section], feature)
    end
    -- With override pages, the empty top-level placeholder is not needed.
    if #self.overrideTabs > 0 then pages[OVERRIDES] = nil end
    for _, key in ipairs(order) do
        local page = pages[key]
        if page then
            local content = CreateFrame("Frame", nil, self.scroll)
            self.contents[key] = content
            content:SetSize(600, 1)
            local y = -12
            for _, section in ipairs(page.order) do
                -- An add-on page needs no heading repeating its own name.
                if section ~= page.sub then
                    self.Options.Text(content, section, y, "GameFontNormalLarge")
                    y = y - 28
                end
                for _, feature in ipairs(page.sections[section]) do
                    -- Own frame per feature, so it can be greyed out as a whole.
                    local area = CreateFrame("Frame", nil, content)
                    area:SetPoint("TOPLEFT", 0, y)
                    area:SetSize(600, 1)
                    local ok, result = self.Try(feature, "RegisterSettings", area, 0)
                    feature.hasSettings, feature.settingsArea = ok, area
                    if ok then
                        area:SetHeight(math.max(1, -result))
                        y = y + result
                    end
                    local failure = feature.failed or not ok and result
                    if failure then
                        self.Options.Text(content, "|cffff6060Stopped after an error. /reload tries again.|r\n"
                            .. failure, y, "GameFontHighlightSmall")
                        y = y - 60
                    end
                end
                y = y - 20
            end
            if #page.order == 0 then
                self.Options.Text(content, "No options available yet.", y)
                y = y - 28
            end
            content:SetHeight(math.max(1, -y))
        end
    end
    -- Only pages with something on them get a tab.
    local shown = 0
    for _, tab in ipairs(tabs) do
        local button = self.tabButtons and self.tabButtons[tab]
        local used = pages[tab] and #pages[tab].order > 0 or tab == OVERRIDES and #self.overrideTabs > 0
        if button then
            button:SetShown(used)
            if used then
                button:SetPoint("TOPLEFT", 16 + shown*120, -44)
                shown = shown + 1
            end
        end
    end
    if self.panel then self:BuildSubTabs() end
    self:SelectOptionsTab(self.selectedOptionsTab or tabs[1])
    self.optionsDirty = false
end

function Toolkit:CreateOptions()
    local panel = CreateFrame("Frame")
    self.panel = panel
    self.Options.Text(panel, "Phoenix WoW Toolkit", -16, "GameFontNormalLarge")
    self.tabButtons = {}
    for _, name in ipairs(tabs) do
        local button = CreateFrame("Button", nil, panel, "PanelTabButtonTemplate")
        button:SetText(labels[name] or name)
        PanelTemplates_TabResize(button,16)
        button:SetScript("OnEnter",nil)
        button:SetScript("OnLeave",nil)
        button:SetScript("OnClick", function() self:SelectOptionsTab(name) end)
        self.tabButtons[name] = button
    end
    self.scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    self.scroll:SetPoint("TOPLEFT", 0, -80)
    self.scroll:SetPoint("BOTTOMRIGHT", -32, 16)
    -- Open on the first tab that has features.
    for _, tab in ipairs(tabs) do
        local used = false
        for _, feature in ipairs(self.features) do
            if featureTab(feature) == tab then used = true; break end
        end
        if used then self.selectedOptionsTab = tab; break end
    end
    local function refresh()
        if self.optionsDirty then self:BuildOptions() end
        for _, feature in ipairs(self.features) do
            if feature.hasSettings then feature.hasSettings = self.Try(feature, "RefreshSettings") end
            if feature.requires and feature.settingsArea then
                self.Options.Block(feature.settingsArea,
                    not feature.available and not feature.failed and feature.reason or nil)
            end
        end
    end
    self.optionsDirty = true
    panel.OnRefresh = refresh
    panel:SetScript("OnShow", refresh)
    self.category = Settings.RegisterCanvasLayoutCategory(panel, "Phoenix WoW Toolkit")
    Settings.RegisterAddOnCategory(self.category)
    refresh()
end
