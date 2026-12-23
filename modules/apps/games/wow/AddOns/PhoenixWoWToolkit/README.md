# Phoenix quality-of-life add-on for World of Warcraft

**Less clutter, fewer small annoyances. Your screen shows what you need, and your mouse does
what you expect.**

![Status: experimental](https://img.shields.io/badge/status-experimental-b7791f)
![Last tested with WoW 12.1.7](https://img.shields.io/badge/last_tested-WoW_12.1.7-2f855a)
![Combat tracking: on ice](https://img.shields.io/badge/combat_tracking-on_ice-4a7fa5)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-6b7280)](LICENSE)

A collection of small fixes for things that bother you every day in the game. Most work right
after installing. Every one has its own switch, and what you don't like you turn off. In the
game it is called **Phoenix WoW Toolkit**.

---

## ✨ What gets better for you

- 🎥 **The camera turns wherever your mouse is.** Hold right-click and drag, even when you
  start on a unit frame or the damage meter. A normal right-click still opens the menu.
- 🐎 **See it before you wear it.** Item tooltips show a 3D preview. Mounts and pets move right
  inside the tooltip. *Needs Dialogue UI.*
- 💍 **One button, two uses.** Click quickly and your action runs without a menu flashing up.
  Hold the button and your OPie ring appears. You choose the timing. *Needs OPie.*
- ❤️ **Your health stays visible while you are hurt.** The bar fades out when you are back at
  full health, not before. All fades run smoother too. *Needs ElvUI.*
- 🧹 **A calmer screen.** The quest tracker loses its big header and extra buttons. Hidden
  cooldown icons no longer open tooltips. Item comparisons lose a repeated block of numbers.
- 🙈 **Off stays off.** The damage meter and the WoW-Pro button bar stay hidden when you hid
  them. *For ToxiUI and WoW-Pro.*

```mermaid
%%{init: {"flowchart": {"curve": "basis", "wrappingWidth": 320}}}%%
flowchart LR
    A("🎥 Drag over<br/>a unit frame") -- before --> A1("🧱 The camera<br/>is stuck")
    A -- now --> A2("🌄 The camera<br/>turns")
    B("❤️ Hurt after<br/>a fight") -- before --> B1("👻 Your health bar<br/>fades away")
    B -- now --> B2("💚 It stays until<br/>you are healed")
    classDef camera fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef health fill:#ffebe8,stroke:#a1736c,color:#1f2937,stroke-width:1px
    classDef stuck fill:#ffebe6,stroke:#a17468,color:#1f2937,stroke-width:1px
    classDef gone fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef turns fill:#faeede,stroke:#957c57,color:#1f2937,stroke-width:1px
    classDef stays fill:#eaf4e3,stroke:#738862,color:#1f2937,stroke-width:1px
    class A camera
    class B health
    class A1 stuck
    class B1 gone
    class A2 turns
    class B2 stays
```

---

## 💍 One button, two uses

With [OPie](https://www.townlong-yak.com/addons/opie) you open a ring of actions around your
mouse. This add-on keeps the ring out of sight when you only want the quick action.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "wrappingWidth": 320}}}%%
flowchart LR
    K("👆 Press your<br/>ring button") -- "quick click" --> Q("⚡ Your action runs<br/>no ring in the way")
    K -- "hold" --> R("💍 The ring<br/>appears") --> C("🎯 Pick<br/>an action")
    classDef press fill:#f8efde,stroke:#907e56,color:#1f2937,stroke-width:1px
    classDef action fill:#f7f0de,stroke:#907e56,color:#1f2937,stroke-width:1px
    classDef ring fill:#dff4fc,stroke:#56899a,color:#1f2937,stroke-width:1px
    classDef pick fill:#ffebe8,stroke:#a1736c,color:#1f2937,stroke-width:1px
    class K press
    class Q action
    class R ring
    class C pick
```

---

## 🧩 Do I need other add-ons?

No. If one is missing, its settings are greyed out and tell you which add-on they need.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "wrappingWidth": 320}}}%%
flowchart LR
    T("🎮 Phoenix<br/>WoW Toolkit") --> W("🌍 Just WoW<br/>camera, quest tracker,<br/>cooldown tooltips, comparisons")
    T --> D("💬 Dialogue UI<br/>3D previews")
    T --> O("💍 OPie<br/>quick click or ring")
    T --> E("🎨 ElvUI, ToxiUI<br/>health bar, smooth fades,<br/>damage meter stays off")
    T --> P("🧭 WoW-Pro<br/>button bar stays hidden")
    classDef game fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef world fill:#e7f1ff,stroke:#6982a4,color:#1f2937,stroke-width:1px
    classDef dialogue fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef ring fill:#dff4fc,stroke:#56899a,color:#1f2937,stroke-width:1px
    classDef skin fill:#fdede0,stroke:#9b785c,color:#1f2937,stroke-width:1px
    classDef guide fill:#f7f0de,stroke:#8f7e56,color:#1f2937,stroke-width:1px
    class T game
    class W world
    class D dialogue
    class O ring
    class E skin
    class P guide
```

---

## 🚀 Install

1. On this page choose **Code → Download ZIP** and unpack it.
2. Rename the unpacked folder to exactly `PhoenixWoWToolkit`.
3. Move it into `World of Warcraft/_retail_/Interface/AddOns/`.
4. Restart the game and type `/pwt` to see all switches.

To update, replace the folder. Your settings stay.

---

## 🔍 Honest status

- 🧪 **Experimental.** I made this for my own game and share it because it may help others.
  Expect rough edges and changes.
- 🎮 **Last played with WoW 12.1.7, in December 2026.** The newest changes have only run in
  automated tests so far, and some features still wait for a thorough check in the game.
- 🆕 **Is your game newer?** Then WoW lists the add-on as out of date. That means it was not
  checked with your version yet. You can still try it with **Load out of date AddOns**.
- 🧊 **Combat tracking is in development and on ice.** It has known bugs, so you won't see it in
  the game.
- 🏦 **Smart bank deposit is in development.** It should send an item to the bank tab that already
  holds it. In my last try it did nothing.

---

## 📚 More

- 🛠️ [Technical guide](docs/TECHNICAL.md): every feature in detail, how it is built, and how to
  add your own.
- 💬 Developed inside [Phoenix](https://github.com/v-avuso/phoenix-os-config). Found a bug? [Describe it here](https://github.com/v-avuso/phoenix-wow-qol-addon/issues),
  [no code needed](CONTRIBUTING.md).
- ⚖️ [MIT licence](LICENSE): free to use, change and share, without any warranty.
  [Notices for included work](docs/TECHNICAL.md#licence-notices).

Not affiliated with Blizzard Entertainment.
