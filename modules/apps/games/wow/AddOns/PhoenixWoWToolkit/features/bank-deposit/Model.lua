local _, Toolkit = ...

-- Pure target selection for a right-click bank deposit. `bank` supplies:
-- tabs (ordered container IDs of the open bank type), selected (open tab ID or
-- nil for a combined view), NumSlots(tab) and Item(tab, slot) -> {itemID, count} or nil.
local Model = {}
Toolkit.BankDepositModel = Model

local function findIn(bank, tab, itemID, count, maxStack)
    local empty, holds
    for slot = 1, bank.NumSlots(tab) or 0 do
        local item = bank.Item(tab, slot)
        if not item then
            empty = empty or slot
        elseif item.itemID == itemID then
            holds = true
            -- Merge only when the whole stack fits; a partial merge leaves a remainder.
            if maxStack and item.count + count <= maxStack then return slot, true end
        end
    end
    return empty, holds
end

-- Returns tab, slot or nil. Tabs already holding the item win over the open tab.
function Model.Choose(bank, itemID, count, maxStack)
    local openSlot
    for _, tab in ipairs(bank.tabs) do
        local slot, holds = findIn(bank, tab, itemID, count, maxStack)
        if holds and slot then return tab, slot end
        if tab == bank.selected then openSlot = slot end
    end
    if openSlot then return bank.selected, openSlot end
end

return Model
