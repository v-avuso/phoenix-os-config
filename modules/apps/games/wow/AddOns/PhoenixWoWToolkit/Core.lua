local addonName, Toolkit = ...
Toolkit.apiVersion = 1
Toolkit.features, Toolkit.byID = {}, {}
_G.PhoenixWoWToolkit = Toolkit

function Toolkit:InitializeFeature(feature)
    local db = PhoenixWoWToolkitDB.features
    if type(db[feature.id]) ~= "table" then db[feature.id] = {} end
    feature.settings = db[feature.id]
    for key, value in pairs(feature.defaults) do
        if type(feature.settings[key]) ~= type(value) then feature.settings[key] = value end
    end
end

-- A feature marked `inDevelopment` exists only after `/pwt dev`: no page, no saved
-- settings, no start. The game reads saved choices after the files, so this applies
-- on loading, not while registering.
local function offered(feature)
    return not feature.inDevelopment or PhoenixWoWToolkitDB.developer == true
end

local function command(message)
    if (message or ""):lower():match("^%s*(.-)%s*$") ~= "dev" then
        Settings.OpenToCategory(Toolkit.category:GetID())
        return
    end
    PhoenixWoWToolkitDB.developer = not PhoenixWoWToolkitDB.developer or nil
    print(("Phoenix WoW Toolkit: unfinished features are %s after /reload."):format(
        PhoenixWoWToolkitDB.developer and "offered" or "hidden"))
end

function Toolkit:RegisterFeature(feature)
    assert(type(feature.id) == "string" and not self.byID[feature.id], "Unique feature id required")
    self.byID[feature.id] = feature
    if self.initialized and not offered(feature) then return feature end
    self.features[#self.features + 1] = feature
    if self.initialized then
        self:InitializeFeature(feature)
        self:RefreshFeatures()
        self.optionsDirty = true
    end
    return feature
end

-- Call one method of a feature. An error reaches the player's error display with
-- its stack, but never the other features. Returns success, then the results.
function Toolkit.Try(feature, method, ...)
    local first, second = ...
    return xpcall(function() return feature[method](feature, first, second) end, function(message)
        geterrorhandler()(message)
        return tostring(message)
    end)
end

-- `addons` lists {folder name, name the player knows}. Returns why the first one that
-- is not loaded keeps something from working, or nil when all are there.
function Toolkit.MissingAddOn(addons)
    for _, addon in ipairs(addons or {}) do
        local folder, name = addon[1], addon[2]
        if not C_AddOns.IsAddOnLoaded(folder) then
            local installed = C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist(folder)
            return ("Needs the add-on %s, which is %s."):format(name, installed and "installed but not loaded" or "not installed")
        end
    end
end

-- A failed feature stays off until the next reload, so the error does not repeat.
local function fail(feature, message)
    feature.failed = feature.failed or message
    feature.available, feature.reason = false, feature.failed
    Toolkit.optionsDirty = true
end

function Toolkit:RefreshFeatures()
    for _, feature in ipairs(self.features) do
        local ok, available, reason = false, nil, nil
        local missing = self.MissingAddOn(feature.requires)
        if missing and not feature.failed then
            -- The saved choice stays and applies again once the add-on is there.
            feature.available, feature.reason = false, missing
        elseif not feature.failed then
            ok, available, reason = self.Try(feature, "GetAvailability")
            if ok then feature.available, feature.reason = available, reason else fail(feature, available) end
        end
        local wanted = ok and available and feature.settings.enabled
        local message
        if wanted and not feature.active then
            ok, message = self.Try(feature, "Enable")
            feature.active = true
            if not ok then fail(feature, message); wanted = false end
        end
        if not wanted and feature.active then
            feature.active = false
            ok, message = self.Try(feature, "Disable")
            if not ok then fail(feature, message) end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, loadedName)
    if event == "ADDON_LOADED" and loadedName == addonName then
        if type(PhoenixWoWToolkitDB) ~= "table" then PhoenixWoWToolkitDB = {} end
        if type(PhoenixWoWToolkitDB.features) ~= "table" then PhoenixWoWToolkitDB.features = {} end
        local features = {}
        for _, feature in ipairs(Toolkit.features) do
            if offered(feature) then
                features[#features + 1] = feature
                Toolkit:InitializeFeature(feature)
            end
        end
        Toolkit.features = features
        Toolkit.initialized = true
        Toolkit:RefreshFeatures()
        Toolkit:CreateOptions()
        SlashCmdList.PHOENIXWOWTOOLKIT = command
        SLASH_PHOENIXWOWTOOLKIT1 = "/pwt"
    elseif Toolkit.initialized then
        local refresh = event == "PLAYER_LOGIN"
        for _, feature in ipairs(Toolkit.features) do
            for _, dependency in ipairs(feature.dependencies or {}) do
                if dependency == loadedName then refresh = true end
            end
            for _, addon in ipairs(feature.requires or {}) do
                if addon[1] == loadedName then refresh = true end
            end
        end
        if refresh then Toolkit:RefreshFeatures() end
    end
end)
