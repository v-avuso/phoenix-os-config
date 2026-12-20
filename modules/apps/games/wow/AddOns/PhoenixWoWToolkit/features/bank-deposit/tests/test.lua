local root = assert(arg[1])
local T = {Options = {}}
function T:RegisterFeature(f) self.feature = f end
function T:RefreshFeatures() end
T.Options.Checkbox = function() return {SetChecked = function() end, SetEnabled = function() end} end

-- Model: pure target choice.
assert(loadfile(root .. '/features/bank-deposit/Model.lua'))('PWT', T)
local M = T.BankDepositModel
local function bank(selected, contents, size)
    local tabs = {}
    for tab in pairs(contents) do tabs[#tabs + 1] = tab end
    table.sort(tabs)
    return {tabs = tabs, selected = selected, NumSlots = function() return size or 3 end,
        Item = function(tab, slot) return contents[tab][slot] end}
end
local ore = function(count) return {itemID = 1, count = count} end
local herb = {itemID = 2, count = 5}

local tab, slot = M.Choose(bank(7, {[6] = {herb}, [7] = {}}), 1, 5, 200)
assert(tab == 7 and slot == 1, 'new item goes to the open tab')
tab, slot = M.Choose(bank(7, {[6] = {herb, ore(10)}, [7] = {}}), 1, 5, 200)
assert(tab == 6 and slot == 2, 'existing stack in another tab wins')
tab, slot = M.Choose(bank(7, {[6] = {herb, ore(198)}, [7] = {}}), 1, 5, 200)
assert(tab == 6 and slot == 3, 'no partial merge: empty slot in the tab that holds the item')
tab, slot = M.Choose(bank(7, {[6] = {herb, ore(198), herb}, [7] = {}}), 1, 5, 200)
assert(tab == 7 and slot == 1, 'full holding tab falls back to the open tab')
tab, slot = M.Choose(bank(8, {[6] = {herb}, [7] = {ore(1), ore(1), ore(1)}, [8] = {}}), 1, 1, 1)
assert(tab == 8 and slot == 1, 'unstackable item in a full tab goes to the open tab')
tab = M.Choose(bank(nil, {[6] = {herb}, [7] = {}}), 1, 5, 200)
assert(tab == nil, 'combined view without an open tab keeps the native deposit')
tab, slot = M.Choose(bank(nil, {[6] = {herb, ore(3)}}), 1, 5, 200)
assert(tab == 6 and slot == 2, 'combined view still merges into an existing stack')
tab = M.Choose(bank(7, {[6] = {herb, herb, herb}, [7] = {herb, herb, herb}}), 1, 5, 200)
assert(tab == nil, 'full bank keeps the native behavior')

-- Feature: hooks, gating and the cursor moves.
local frames, events, moves, cursor, combat, modifier = {}, {}, {}, false, false, false
local function itemButton(bag, slot)
    local b = {scripts = {}, BagID = bag}
    function b:IsForbidden() return false end
    function b:IsObjectType(t) return t == 'ItemButton' or t == 'Button' end
    function b:GetBagID() return bag end
    function b:GetID() return slot end
    function b:HookScript(name, fn) self.scripts[name] = fn end
    frames[#frames + 1] = b
    return b
end
EnumerateFrames = function(f)
    if not f then return frames[1] end
    for i, x in ipairs(frames) do if x == f then return frames[i + 1] end end
end
CreateFrame = function() return {RegisterEvent = function(_, e) events[e] = true end,
    UnregisterAllEvents = function() events = {handler = events.handler} end,
    SetScript = function(_, _, fn) events.handler = fn end} end
C_Timer = {After = function(_, fn) fn() end}
InCombatLockdown = function() return combat end
IsModifierKeyDown = function() return modifier end
CursorHasItem = function() return cursor end
ClearCursor = function() cursor = false end
Enum = {BankType = {Character = 0, Account = 2}}
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
local contents = {[0] = {ore(5)}, [6] = {herb, ore(10)}, [7] = {}}
C_Container = {
    GetContainerItemInfo = function(bag, slot)
        local i = contents[bag] and contents[bag][slot]
        return i and {itemID = i.itemID, stackCount = i.count, isLocked = i.locked}
    end,
    GetContainerNumSlots = function() return 3 end,
    PickupContainerItem = function(bag, slot) moves[#moves + 1] = {bag, slot}; cursor = #moves % 2 == 1 end,
}
C_Item = {GetItemMaxStackSizeByID = function() return 200 end}
local allowed = true
local notes = {}
DEFAULT_CHAT_FRAME = {AddMessage = function(_, text, r) assert(r == nil, 'standard colour'); notes[#notes + 1] = text end}
C_Bank = {FetchPurchasedBankTabData = function() return {{ID = 6, name = 'Herbs'}, {ID = 7, name = ''}} end,
    IsItemAllowedInBankType = function() return allowed end}
ItemLocation = {CreateFromBagAndSlot = function() return {} end}
local shown = true
BankFrame = {IsShown = function() return shown end, GetActiveBankType = function() return 0 end}
BankPanel = {GetSelectedTabID = function() return 7 end}

assert(loadfile(root .. '/features/bank-deposit/Feature.lua'))('PWT', T)
local f = T.feature; f.settings = {enabled = true}
assert(f:GetAvailability())
f:Enable(); f.active = true
local bagButton = itemButton(0, 1)
events.handler(nil, 'BANKFRAME_OPENED')
local down = assert(bagButton.scripts.OnMouseDown, 'bag buttons are hooked when the bank opens')
down(bagButton, 'LeftButton'); assert(#moves == 0, 'left click untouched')
modifier = true; down(bagButton, 'RightButton'); assert(#moves == 0, 'modified click untouched')
modifier, combat = false, true; down(bagButton, 'RightButton'); assert(#moves == 0, 'combat untouched')
combat = false; allowed = false; down(bagButton, 'RightButton'); assert(#moves == 0, 'disallowed item untouched')
allowed = true; down(bagButton, 'RightButton')
assert(#moves == 2 and moves[1][1] == 0 and moves[2][1] == 6 and moves[2][2] == 2 and not cursor,
    'merge into the existing stack in tab 6')
assert(#notes == 1 and notes[1] == 'Item found in bank tab 1 (Herbs), deposited there.', 'other-tab deposit is announced')
contents[0][1] = herb; moves = {}
down(bagButton, 'RightButton')
assert(#moves == 2 and moves[2][1] == 6 and moves[2][2] == 1, 'herb merges into its stack in tab 6')
contents[0][1] = {itemID = 3, count = 1}; moves = {}
down(bagButton, 'RightButton')
assert(#moves == 2 and moves[2][1] == 7 and moves[2][2] == 1, 'new item goes to the open tab 7')
assert(#notes == 2, 'open-tab deposit stays silent')
contents[0][1].locked = true; moves = {}
down(bagButton, 'RightButton'); assert(#moves == 0, 'locked item untouched')

-- ElvUI owns the open tab when its bank window is shown.
contents[0][1] = {itemID = 3, count = 1}; moves = {}
ElvUI = {{GetModule = function() return {BankFrame = {IsShown = function() return true end, bankType = 0},
    BankTab = 6, db = {bankCombined = false}} end}}
down(bagButton, 'RightButton')
assert(#moves == 2 and moves[2][1] == 6 and moves[2][2] == 3, 'ElvUI selected tab 6 is used')
ElvUI = nil

events.handler(nil, 'BANKFRAME_CLOSED'); moves = {}
down(bagButton, 'RightButton'); assert(#moves == 0, 'closed bank untouched')
events.handler(nil, 'BANKFRAME_OPENED'); f:Disable(); f.active = false
down(bagButton, 'RightButton'); assert(#moves == 0, 'disabled feature is inert')
print('Bank deposit: tab choice, gating, ElvUI tab and disable passed')
