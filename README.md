<img src="assets/phoenix-logo.svg" alt="" width="88" align="right">

# Phoenix OS

**A Linux workstation that AI agents can safely maintain.** Ask for a change in plain
words. An agent makes it, tests it and puts it live, a second AI checks it for risks
first, and every step can be undone from the boot menu.

Phoenix is a complete [NixOS](https://nixos.org) setup, in daily use on one computer.
Take single parts of it, learn from it, or use it as the starting point for your own.

---

## ✨ What makes it different

- 🤖 **Agents do the work**: Claude Code and Codex read the repository's rules, change
  the system in a private copy, run the tests and deploy the result.
- 🛂 **Agents never get root** (full control): they ask a small gatekeeper that knows a
  fixed list of commands and wants a reason for each.
- 🛡️ **A second AI reads what agents deploy**: it sees the exact difference, has no tools
  and can block it. You are asked only when you want to overrule it. Routine package
  updates follow fixed rules instead.
- ⏪ **Undo from the boot menu**: every change is a new version of the whole system. The
  earlier ones stay available.
- 🌳 **One history for the entire system**: packages, services, desktop and security are
  text in Git, each change with its reason. No forgotten tweaks.
- 🔄 **Updates itself carefully**: new packages are built and checked in the evening and
  wait for the next restart. Your unfinished work is left alone.
- 🧩 **Made of independent parts**: every feature is one folder with its code, tests and
  documentation. One file shows how the desktop parts are connected.
- 🩹 **Fixes with an expiry date**: every local fix for a bug in other software says why
  it exists and when it can go.

---

## 🗺️ How a change reaches the system

```mermaid
%%{init: {"flowchart": {"curve": "basis"}}}%%
flowchart LR
    A("🤖 Agent changes<br/>a private copy") --> B("🧪 Build and tests")
    B --> C("🛂 Gatekeeper<br/>(fixed commands)")
    C --> D("🛡️ AI security<br/>review")
    D -- pass --> G("📦 New system version")
    D -- block --> F("📝 Agent reports,<br/>you decide")
    F -- overrule --> E("👤 One confirmation<br/>by fingerprint")
    E --> G
    B -- fail --> S("🛑 Nothing changes")
    F -- agree --> S
    G -. "broken later" .-> R("⏪ Start the<br/>previous version")

    classDef agent fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef tests fill:#dff6f0,stroke:#578c81,color:#1f2937,stroke-width:1px
    classDef broker fill:#e8f1ff,stroke:#6c81a5,color:#1f2937,stroke-width:1px
    classDef review fill:#dff5fc,stroke:#568999,color:#1f2937,stroke-width:1px
    classDef report fill:#faeede,stroke:#957c57,color:#1f2937,stroke-width:1px
    classDef human fill:#e6f1ff,stroke:#6783a4,color:#1f2937,stroke-width:1px
    classDef generation fill:#fdeddf,stroke:#9a795a,color:#1f2937,stroke-width:1px
    classDef unchanged fill:#ffebe8,stroke:#a1736c,color:#1f2937,stroke-width:1px
    classDef rollback fill:#fdeddf,stroke:#9a795b,color:#1f2937,stroke-width:1px
    class A agent
    class B tests
    class C broker
    class D review
    class F report
    class E human
    class G generation
    class S unchanged
    class R rollback
```

---

## 🧰 Parts you can reuse

Each folder explains itself. Copy one, or point your coding agent at it.

| Part | What it does for you |
| --- | --- |
| 🛂 [Agent gatekeeper and review](modules/development/ai/agent/README.md) | Lets coding agents deploy a NixOS system without root |
| 🔄 [Automatic updates](modules/services/updates/README.md) | Builds updates in the evening, ready for the next restart |
| 💾 [Backups](modules/services/backup/README.md) | Encrypted, versioned and checked copies with Rustic |
| 🧹 [Cleanup](modules/services/nix-gc/README.md) | Removes old system versions, but never the last one known to start |
| 🎛️ [Mutable settings](modules/mutable-settings/README.md) | Settings in Nix that you can still change inside the app |
| 🖥️ [Monitor workspaces](desktop/workspaces/README.md) | Every screen gets its own workspaces and an overview (Hyprland) |
| 🖱️ [Radial menus](desktop/kando/README.md) | Hold a mouse button, flick, done. The menu depends on the app |
| 🪟 [Windows return after a restart](desktop/hypr-persist/README.md) | Restores apps, places and tiling, even several browser windows |
| ⌨️ [Caps Lock symbol layer](modules/keyd/README.md) | Umlauts, €, dash on a US keyboard, in every app |
| 🌀 [Fan control](hardware/fan-control/README.md) | Quiet fans with a firmware fallback for MSI boards with NCT6687D |

### Published on their own

These parts are prepared for repositories of their own. All work happens here, and the
repositories follow automatically.

<!-- Checked against config/published-modules by tests/architecture.py. -->
| Module | What it does | Repository |
| --- | --- | --- |
| [phoenix-letter](modules/apps/documents/typst/templates/phoenix-letter) | German formal letters in DIN 5008-B layout, from Markdown or Typst | not yet |
| [phoenix-wow-toolkit](modules/apps/games/wow/AddOns/PhoenixWoWToolkit) | Small quality-of-life features for World of Warcraft | [phoenix-wow-toolkit](https://github.com/v-avuso/phoenix-wow-qol-addon) |

---

## 🧱 How it is built

```mermaid
%%{init: {"flowchart": {"curve": "basis", "subGraphTitleMargin": {"top": 10, "bottom": 6}}}}%%
flowchart LR
    subgraph Repo["🌳 This repository"]
        H("💻 hosts/<br/>one folder per computer")
        D("🖼️ desktop/<br/>Hyprland desktop")
        M("🧩 modules/<br/>services and apps")
        X("🔌 hardware/<br/>device fixes")
    end
    H --> B("🏗️ Nix build<br/>(repeatable)")
    D --> B
    M --> B
    X --> B
    B --> G("📦 System versions<br/>in the boot menu")
    M -. "one push" .-> P("🪞 Published modules")

    classDef host fill:#def5fb,stroke:#558998,color:#1f2937,stroke-width:1px
    classDef desktop fill:#faeede,stroke:#957b57,color:#1f2937,stroke-width:1px
    classDef modules fill:#e8f4e4,stroke:#6f8966,color:#1f2937,stroke-width:1px
    classDef hardware fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef build fill:#fdede0,stroke:#9b785b,color:#1f2937,stroke-width:1px
    classDef generation fill:#fdeddf,stroke:#9a795a,color:#1f2937,stroke-width:1px
    classDef mirror fill:#feede0,stroke:#9c785d,color:#1f2937,stroke-width:1px
    class H host
    class D desktop
    class M modules
    class X hardware
    class B build
    class G generation
    class P mirror
    style Repo fill:none,stroke:#748862,stroke-width:1px,stroke-opacity:0.6,stroke-dasharray:2 5,rx:14,ry:14
```

A computer is described by its generated hardware file and a short list of choices. The
rest is shared. The [architecture](docs/ARCHITECTURE.md) fits on one page.

---

## 🧭 How it compares

Based on the projects' public documentation, checked in December 2026.

| | Phoenix | [Omarchy](https://omarchy.org) | [Guix System](https://guix.gnu.org) | Plain NixOS |
| --- | --- | --- | --- | --- |
| Whole system as code | ✅ | ❌ config files on Arch | ✅ | ✅ |
| Start an earlier state | ✅ system | ✅ system and files | ✅ system | ✅ system |
| AI agents included | ✅ | ✅ | ❌ | ❌ |
| Gatekeeper for agents | ✅ | ❌ | ❌ | ❌ |
| AI review before a change goes live | ✅ | ❌ | ❌ | ❌ |
| Installer for everyone | ❌ | ✅ | ✅ | ✅ |

- **Omarchy** is the better choice if you want a polished desktop today. Its agents work
  with your own rights, and its snapshots cover files too. Phoenix puts a review between
  the agent and your system, and ties every version to an exact change.
- **NixOS rather than Guix**, because of its larger package collection and its support for
  drivers such as NVIDIA's.
- **[Agentix](https://discourse.nixos.org/t/agentic-control-layer-for-nixos-that-proposes-patches-instead-of-mutating-directly/77419)**
  lets an agent propose NixOS changes for a person to approve. Phoenix lets reviewed
  changes go live and asks only about the blocked ones.

---

## ⚖️ Honest limitations

- 🖥️ **Proven on one computer**: other hardware is supported by design, but nobody has
  installed it there yet. Expect to adapt graphics and device fixes.
- 🔍 **A review is a filter, not a guarantee**: it lowers the risk of agent mistakes. It
  does not prove that a change is safe.
- 💾 **Going back restores the system, not your files**: documents need the
  [backups](modules/services/backup/README.md), which cover selected folders.
- 🧱 **Apps are not isolated yet**: agents rely mainly on their built-in sandboxes, and
  outgoing connections are recorded but not blocked.
- 📚 **Nix takes time to learn**: agents handle most of it, but knowing it helps when
  something breaks.

---

## 🚀 Getting started

**Look around:** start with the [architecture](docs/ARCHITECTURE.md), or ask your coding
agent what in this repository could help you.

**Set it up on your computer** (with NixOS installed):

1. Clone the repository, enter its folder (`cd phoenix-os-config`), and put your name,
   paths and Git identity into [`config/user.nix`](config/user.nix).
2. Describe your computer. This detects disks, drivers and monitors and writes them to
   `hosts/my-pc/`:

   ```sh
   nix-shell -p git jq --run 'commands/phoenix-new-host my-pc'
   ```

3. Read the new files and try the build. NVIDIA graphics need manual setup:
   [`hosts/phoenix/graphics.nix`](hosts/phoenix/graphics.nix) is a working example.

   ```sh
   nixos-rebuild build --flake .#my-pc
   ```

4. Happy with it? `sudo nixos-rebuild boot --flake .#my-pc`, then restart. Your old
   system stays in the boot menu.

**Agents cannot deploy there yet.** The `phoenix-*` deploy commands, the gatekeeper and
the nightly updates recognize only the original computer so far. Agents can still change
and test the configuration; you put it live with `nixos-rebuild` as above.

A fresh disk is covered in the [recovery runbook](docs/RECOVERY_RUNBOOK.md#new-disk-or-new-computer).

---

## 🔮 Where it is heading

**Phoenix** stands for a system that renews itself instead of slowly aging.

- 📦 **App capsules**: every app keeps its files in one place. Uninstall it and nothing is
  left behind.
- 🔐 **Least access**: apps and agents see only the files that concern them.
- 🪞 **More published modules**: useful parts get their own repositories.
- 💻 **More computers**: the same setup on any hardware, without editing files by hand.

More in the [vision](docs/VISION.md).

---

## 📚 Documentation

- 🧱 [Architecture](docs/ARCHITECTURE.md): how it is organized, how to add a part
- 🛠️ [Operations](docs/OPERATIONS.md): daily commands and settings
- 🚑 [Recovery](docs/RECOVERY_RUNBOOK.md): when something breaks, or for a new computer
- 🛂 [Agent containment](docs/AGENT_SANDBOX.md): what agents may do
- 🤖 [AGENTS.md](AGENTS.md): rules for agents working here
- 🧪 [Checks](tests/README.md): how changes are tested
