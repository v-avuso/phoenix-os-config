local _, Toolkit = ...
local Model = Toolkit.BankDepositModel
local feature = {id = 'bankDeposit', overrides = 'Blizzard UI', section = 'Bank', defaults = {enabled = true},
    dependencies = {'ElvUI'}}

local hooked = setmetatable({}, {__mode = 'k'})
local bankOpen = false

function feature:GetAvailability()
    return not not (C_Container and C_Container.PickupContainerItem and C_Bank
        and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType)
end

-- ElvUI replaces the bank window and keeps its own tab selection.
local function elvBank()
    local E = _G.ElvUI and _G.ElvUI[1]
    local B = E and E.GetModule and E:GetModule('Bags', true)
    local frame = B and B.BankFrame
    if not (frame and frame:IsShown() and frame.bankType ~= nil) then return end
    local warband = frame.bankType == Enum.BankType.Account
    local combined = B.db and B.db[warband and 'warbandCombined' or 'bankCombined']
    return frame.bankType, not combined and B.BankTab or nil
end

local function blizzardBank()
    local frame, panel = _G.BankFrame, _G.BankPanel
    if not (frame and frame:IsShown() and frame.GetActiveBankType) then return end
    local bankType = frame:GetActiveBankType()
    if bankType == nil then return end
    return bankType, panel and panel.GetSelectedTabID and panel:GetSelectedTabID() or nil
end

local function itemAt(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info and info.itemID then return {itemID = info.itemID, count = info.stackCount or 1, locked = info.isLocked} end
end

function feature:Target(bag, slot)
    local bankType, selected = elvBank()
    if bankType == nil then bankType, selected = blizzardBank() end
    if bankType == nil then return end
    local item = itemAt(bag, slot)
    if not item or item.locked then return end
    local location = ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot)
    if location and C_Bank.IsItemAllowedInBankType
        and not C_Bank.IsItemAllowedInBankType(bankType, location) then return end
    -- Blizzard confirms refundable Warband deposits itself; keep that prompt.
    if location and BankUtil_IsAccountBankDepositRefundable
        and BankUtil_IsAccountBankDepositRefundable(location) then return end
    local tabs, labels = {}, {}
    for index, data in ipairs(C_Bank.FetchPurchasedBankTabData(bankType) or {}) do
        tabs[#tabs + 1] = data.ID
        labels[data.ID] = (data.name and data.name ~= '') and ('tab ' .. index .. ' (' .. data.name .. ')') or ('tab ' .. index)
    end
    local maxStack = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(item.itemID)
    local tab, target = Model.Choose({tabs = tabs, selected = selected,
        NumSlots = C_Container.GetContainerNumSlots, Item = itemAt}, item.itemID, item.count, maxStack)
    -- Name the destination only when it is not the tab on screen.
    local note = tab and selected and tab ~= selected and labels[tab] or nil
    return tab, target, note
end

local function announce(bag, slot, label)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local item = info and info.hyperlink or 'Item'
    local chat = DEFAULT_CHAT_FRAME
    -- AddMessage without a colour uses the frame's standard text colour.
    if chat then chat:AddMessage(item .. ' found in bank ' .. label .. ', deposited there.') end
end

-- Runs on mouse down, before the native right-click deposit on release. Moving
-- the item first leaves the native deposit an empty or busy slot, so nothing
-- else moves. Native secure handlers and attributes are never replaced.
local function onMouseDown(button, mouse)
    if mouse ~= 'RightButton' or not feature.active or not bankOpen or InCombatLockdown()
        or IsModifierKeyDown() or CursorHasItem() then return end
    local bag = button.BagID or (button.GetBagID and button:GetBagID())
    local slot = button.SlotID or button:GetID()
    if type(bag) ~= 'number' or bag < 0 or bag > (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) then return end
    local tab, target, note = feature:Target(bag, slot)
    if not tab then return end
    if note then announce(bag, slot, note) end
    C_Container.PickupContainerItem(bag, slot)
    C_Container.PickupContainerItem(tab, target)
    if CursorHasItem() then ClearCursor() end
end

-- Any bag UI built on Blizzard's container item template (Blizzard bags, ElvUI).
function feature:HookButtons()
    local frame = EnumerateFrames()
    while frame do
        if not hooked[frame] and not frame:IsForbidden() and frame:IsObjectType('ItemButton')
            and type(frame.GetBagID) == 'function' and frame.HookScript then
            hooked[frame] = true
            frame:HookScript('OnMouseDown', onMouseDown)
        end
        frame = EnumerateFrames(frame)
    end
end

local events = CreateFrame('Frame')
events:SetScript('OnEvent', function(_, event)
    if event == 'BANKFRAME_OPENED' then
        bankOpen = true
        feature:HookButtons()
        -- Bag windows may build their buttons after the bank opens.
        C_Timer.After(0, function() if bankOpen and feature.active then feature:HookButtons() end end)
    elseif event == 'BANKFRAME_CLOSED' then
        bankOpen = false
    end
end)

function feature:Enable()
    events:RegisterEvent('BANKFRAME_OPENED')
    events:RegisterEvent('BANKFRAME_CLOSED')
end
function feature:Disable()
    events:UnregisterAllEvents()
    bankOpen = false
end

function feature:RegisterSettings(panel, y)
    self.checkbox = Toolkit.Options.Checkbox(panel, 'Smart bank right-click', y,
        self.settings, 'enabled', function() Toolkit:RefreshFeatures() end,
        'Right-click sends an item to the bank tab that already holds it. Otherwise it goes to the open tab.')
    return y - 64
end
function feature:RefreshSettings()
    self.checkbox:SetChecked(self.settings.enabled)
    self.checkbox:SetEnabled(self.available)
end
Toolkit:RegisterFeature(feature)
