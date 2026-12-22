# World of Warcraft

Add-ons, their updates, the TSM companion and Phoenix's own
[toolkit add-on](AddOns/PhoenixWoWToolkit/README.md) for the existing Lutris installation.
Settings, key bindings and `WTF` belong to the player; nothing here changes them.

## Commands

Close the game before anything that writes add-ons, and do not start it meanwhile.

```sh
wow-addons list --format detailed
wow-addons sync                       # install what the list has and the game lacks
wow-addons update                     # add --dry-run to only compare
wow-addons remove SOURCE              # after deleting the line from the list and deploying
wow-addons sync-forever               # the same list idea for Forever
wow-addons scheduled-update --force   # run the nightly job now
journalctl --user -u wow-addons-update.service
```

`sync` uses the deployed list, so deploy a change first. It never removes anything: an
add-on that is removed while the old list is deployed comes back.

## Who installs what

Every add-on has exactly one manager. Two of them updating the same folder breaks it.

- **instawow** installs [`wow-addons.json`](wow-addons.json) for Retail and
  [`wow-addons-forever.json`](wow-addons-forever.json) for Forever, every night.
- **WowUp-CF** installs what only CurseForge offers, because instawow would need a paid or
  unavailable access token: Details!, RareScanner, World Quest Tracker, TradeSkillMaster,
  Leatrix Plus and Maps, OPie, DynamicCam, Ultimate Mouse Cursor, Better Fishing, Home
  Bound, BugGrabber, BugSack, Syndicator and GuildFinder+. Update them one by one, never with
  *Update All*.
- **TSM's own app** updates TradeSkillMaster and its AppHelper while it runs.

WowUp also lists folders it does not own after a scan. Set **Ignore** and **Auto Update off**
for every instawow add-on and both TSM ones; a mixed selection can need a second click on
Ignore. A rescan rebuilds these entries, so check them again afterwards.

Tried and left out:

- **Hide Vendor Sell Price:** ElvUI adds the price again.
- **OPie: ElvUI Skin:** OPie itself rejects its interface on the current client.
- **Rematch:** the original did not work on 12.1.
- **Altoholic:** Syndicator covers it without replacing the bags.
- **WorthIt, ObjectiveBarManager, DamageMeterKeybind:** CurseForge only; install with WowUp
  if wanted.

## Nightly update

- **When:** 05:00 Europe/Berlin, or later that day when the computer was off. Each client is
  done once per day and does not depend on the other. It skips while WoW runs.
- **Failures:** retried after 1, 5 and 15 minutes. A failed day is skipped quietly; the third
  one in a row notifies. A Wi-Fi card that does not wake up is not worth a message.
- **Clients:** `phoenix.wow.updates.{retail,forever}.enable`. On this computer Forever is
  paused.
- **`phoenix.wow.updates.warnOnlyAddons`:** sources whose errors do not fail the day.
- **[Bounded ranges patch](patches/README.md):** GitHub refuses the kind of partial download
  instawow asks for, which made it fetch whole voice packs of 500 MB just to compare versions.

**Forever:** WoWInterface has no choice by client, so those sources are skipped, except
TomTom, whose archive serves both. GitHub sources without a matching release are skipped and
tried again on every sync. A matching release does not prove that it works in the game.

## Patches at launch

The Battle.net menu entry repairs known add-ons before it starts Lutris: OPie (hidden quick
actions), ToxiUI's [damage meter skin](patchers/toxiui-damage-meter.py) and World Quest
Tracker's [race minimap](patchers/worldquesttracker-race-minimap.py). A patch stays until
the add-on is updated. If it no longer fits, the original stays, a notification appears and
the game starts. Starting through Lutris directly, or while WoW runs, skips this.

`phoenix.wow.extraAddonPatchers` adds one, or disables one with an empty list. The command
gets the installed folder and a new one to fill. It exits with success and no folder when
nothing is to be done, and with an error and a short reason when the add-on does not fit.

## TSM companion

The Battle.net entry also starts TSM's official Linux app, and a timer starts it when WoW was
launched another way. It closes shortly after the game; opened by hand from the menu, it stays.
On the first launch sign in and, if asked, choose the `World of Warcraft` folder.

`tsm-app.nix` pins only the first installation. The app then updates its own writable copy in
`~/.local/share/tradeskillmaster-appimage`, which rebuilds leave alone. Its processes run in
one user service, so an updater that restarts the app is still closed with the game.

## In the game

One add-on per job, so that they do not fight:

| Job | Add-on |
| --- | --- |
| Layout, bars, bags, repairs, selling, key bindings | ElvUI with ToxiUI |
| Moving Blizzard windows | BlizzMove; WindTools steps back by itself |
| Guides, waypoints, arrow | WoW-Pro, TomTom, Waypoint UI |
| Quest chains, map pins, gathering | BtWQuests, HandyNotes, GatherMate2 |
| Quest dialogue, camera | Dialogue UI with its camera movement off, DynamicCam |
| Boss warnings, inventory search | DBM, Syndicator |

Leave the repair, selling and quest automation of Leatrix Plus off.

| Command | Opens |
| --- | --- |
| `/pwt` | Phoenix toolkit |
| `/ec`, `/moveui`, `/kb`, `/tx settings` | ElvUI, its movers, key bindings, ToxiUI |
| `/btwquests`, `/wow-pro`, `/tomtom`, `/handynotes`, `/routes` | Questing and maps |
| `/dbm`, `/details`, `/gtfo`, `/mdt`, `/warpdeplete`, `/keystoneloot` | Combat and dungeons |
| `/opie`, `/dc`, `/ltp`, `/ltm`, `/clnsettings` | Rings, camera, Leatrix, quest voices |
| `/syns item`, `/tsm`, `/mkpt`, `/simc`, `/rarity` | Inventory, trade, crafting, simulation |
| `/bugsack`, `/sam` | Errors, add-on manager |

Avoid `/wp`; WoW-Pro and Waypoint UI both use it.

**RollAway** passes bonus rolls so that Voidcores are saved. For each character: in `/raw`
enable *Prey*, *all Delves*, and *Raid Finder* and *Normal* for whole raids; leave *Heroic*,
*Mythic*, single bosses and all dungeons off, and pass keys below +10 by hand, because it has no
limit by key level. In `/raw features` turn off everything unrelated, such as closing the
loot history.

## Known problems

- **D3D12 loses the graphics device** about every half hour since December 2026. The log
  (`_retail_/Logs/gx.log`) shows two causes: no free render target descriptors, a
  [known WoW problem](https://us.forums.blizzard.com/en/wow/t/dx12-crashing-after-failing-to-allocate-d3d12-descriptor/949151)
  that many dressing-room models plausibly trigger, and a hang without any error in the driver,
  [reported](https://us.forums.blizzard.com/en/wow/t/2359917) for global illumination on Linux.
  Options: `SET gxApi "D3D11"`, or `graphicsLightMode "1"`. The Hyprland fullscreen rule only
  reacts to the loss. Lutris always uses the newest GE-Proton; pin it before comparing.
- **Blizzard's damage meter** sometimes opens center-right until Edit Mode is opened. No
  installed add-on moves it; unexplained. Keep WindTools' damage meter layout module off.
- **WowUp-CF** runs on native Wayland, because it crashed when the X11 socket was missing.
  It keeps running in the tray unless *Options → Application → Minimize on Close* is off.
- **Kando** recognizes the game by its window class `wow.exe`. Native Wayland windows carry no
  game hint, and Battle.net can start either kind.

## Files and recovery

- **Game:** `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_` and
  `_forever_`, with add-ons in `Interface/AddOns` and settings in `WTF`.
- **instawow:** `~/.config/instawow/profiles/phoenix-retail/` (`db.sqlite` lists what it owns).
  Its GitHub sign-in is plain text in `~/.config/instawow/config.json`; keep it private.
  On a new computer:
  `umask 077; instawow -p phoenix-retail profile configure global_config.access_tokens.github`
- **State and backups:** `~/.local/state/phoenix-wow/`. `backups/` holds private copies of the
  add-ons, `WTF` and the database from October 2026.

To restore, stop `wow-addons-update.timer` and close WowUp. Put the current files aside, then
restore the add-ons, `WTF` and database of the same backup together, without a newer
`db.sqlite-wal` or `-shm`. Deploy the matching list before starting the timer, and check
WowUp's Ignore flags.

instawow is pinned to 7.3 because the 7.0 of Nixpkgs rejects the current catalogue. Remove the
pin when Nixpkgs has caught up.

[VISION.md](VISION.md) describes a possible future, not the present.
