# Smart bank deposit

## Intentions

- Problem: with the bank open on a later tab, a plain right-click on a bag item
  deposits it into the first character bank tab, wherever the open tab is.
- Outcome: right-click files the item where it belongs. A tab that already holds
  the item wins (merging into a stack the whole stack fits, else an empty slot in
  that tab). An item the bank doesn't hold goes to the open tab. On by default.
- Constraints: never replace Blizzard's secure click handler or attributes, stay
  out of combat, and fall back to the native deposit whenever no target fits.

## Behavior

On mouse down of a plain right-click while the bank is open, the feature picks the
item up and places it into the chosen slot with `C_Container.PickupContainerItem`.
The native right-click on release then finds an empty or busy slot. Modified clicks,
an item already on the cursor, locked items, items the open bank type refuses and
refundable Warband deposits (Blizzard's confirmation) keep native behavior. So do a
full bank, a full holding tab without room in the open tab, and ElvUI's combined
bank view when the item is not already stored. Only tabs of the open bank type
(character or Warband) are searched, since the other type cannot be reached there.

The open tab comes from ElvUI's bank window when it is shown, otherwise from
Blizzard's `BankPanel:GetSelectedTabID()`. Bag buttons from any UI built on
Blizzard's container item template (Blizzard bags, ElvUI) are hooked when the bank
opens. When the item goes to a tab other than the open one, a chat line in the
standard text colour names that tab (for example "found in bank tab 3 (Herbs),
deposited there"). Blizzard's own right-click only passes the bank type, never a tab, which is
why the target must be chosen here.

## Alternatives

[ABC WoW: Right Click Current Bank Tab Deposit](https://www.curseforge.com/wow/addons/abc-wow-rightclickcurrentbanktabdeposit)
deposits into the open tab only (no same-item routing) and is all rights reserved.
[OneWoW Direct Deposit](https://www.curseforge.com/wow/addons/onewow-direct-item-deposit)
automates list-based gold/item transfers on bank open, not right-click routing.

## Acceptance (in game)

- Bank open on tab 2: right-click a new item, it lands in tab 2.
- Right-click an item stored in tab 3 while tab 2 is open: it joins tab 3 and a
  white chat line names tab 3.
- A full stack in tab 3: the item takes an empty slot in tab 3.
- No red error text and no second item moving on release. If the native click
  reports a busy item, record it here; a delayed fallback may be needed.
- Warband tab open: soulbound items keep the native refusal.
- Disable in `/pwt`: right-click deposits natively again.

## Status and follow-ups (2026-12-22)

- Reported dead in game (no move, no routing note) with no Lua error or blocked
  action. `/pwtbank` toggles a chat trace (bank window source, hooked buttons,
  bank type, open tab, per-click decision); the first in-game trace is pending.
  If it shows a chosen move that never happens, the client blocks
  `PickupContainerItem` for add-ons, which would also rule out the sort below.
- Requested, not built: the bank sort button (ElvUI and Blizzard) asks for
  confirmation and then sorts only the open tab, on by default. Blizzard has no
  per-tab sort API, so it needs add-on moves; build it after the trace confirms
  moves work. Native per-tab "Assigned to" settings drive Blizzard's auto deposit
  and cleanup; a new item could prefer its assigned tab (offered, undecided).
