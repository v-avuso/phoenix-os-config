# 🔥 Phoenix OS config

**A NixOS workstation that AI agents can safely maintain.** Every part of the
operating system is described in code, versioned in Git, reviewed before it goes
live, and can be rolled back in one step. Agents do the work. A human approves
with a single system prompt.

This is the daily-driver configuration of a single workstation, published as a
reference and a toolbox. It is not a ready-made distribution.

---

## ✨ What makes it different

- 📜 **Declarative OS (NixOS)**: the whole system (packages, services, desktop,
  security policy) is written as code. The machine is what the repository says,
  so there is no hidden drift.
- 🌳 **Git as the system history**: every change is a reviewed commit with a
  written reason. You can see who changed what, when and why, for the entire OS.
- 🤖 **Agent-first workflow**: coding agents (Claude Code, Codex) work in their
  own Git worktrees, test their change, and deploy it themselves. Repository
  rules live in [AGENTS.md](AGENTS.md), so any agent harness picks them up.
- 🛂 **Privileged broker**: agents never get root. They ask a small broker
  (`phoenix-authorize`) to run a fixed set of commands, with a stated reason.
  If the AI review passes, the deployment goes ahead with no popup. Only a
  deliberate override of a blocked change asks the human for one user
  authorization dialog, never for typed commands.
- 🛡️ **AI security reviewer**: before an agent deployment goes live, a separate,
  locked-down Claude reviewer reads the exact diff and can block it. It has hard
  limits on context, turns and cost. Routine package updates from the NixOS
  channels skip the AI and cost nothing.
- ⏪ **Rollback at boot**: each deployment creates a new system generation. If
  something breaks, pick the previous one from the boot menu. See
  [rolling back](#-rolling-back) for what this does and does not restore.
- 🩹 **Patch catalog**: local fixes for upstream bugs live in one
  [catalog](config/update-patches/README.md), each with its reason, upstream
  link and removal condition. Nix rebuilds the patched package from source, so
  the fix is part of the system, not a manual tweak.
- 🔄 **Self-updating, safely**: a scheduled updater refreshes packages in an
  isolated worktree, builds them, and stages them for the next boot. It never
  rewrites history or touches your unfinished work.
- 🧪 **Tested like software**: modules ship with their own tests, including
  disposable virtual machines for risky changes (boot, services, rollback).

---

## 🗺️ How a change reaches the system

```mermaid
%%{init: {"flowchart": {"curve": "basis"}}}%%
flowchart LR
    A("🤖 Agent edits<br/>in a Git worktree") --> B("🧪 Build and tests")
    B --> C("🛂 Broker<br/>(fixed commands only)")
    C --> D("🛡️ AI security<br/>review of the diff")
    D -- "pass, no popup" --> G("📦 New system generation")
    D -- block --> F("📝 Agent reports,<br/>you decide")
    F -- "approved on purpose" --> E("👤 One user<br/>authorization dialog")
    E --> G
    B -- fail --> S("🛑 Nothing deployed,<br/>system stays as is")
    F -- declined --> S
    G --> H("🌳 Merged to main")
    G -. "broken later" .-> R("⏪ Boot the previous generation")

    %% Colors follow each node's emoji: emoji-color 🤖=agent 🧪=tests ...
    classDef agent fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef tests fill:#dff6f0,stroke:#578c81,color:#1f2937,stroke-width:1px
    classDef broker fill:#e8f1ff,stroke:#6c81a5,color:#1f2937,stroke-width:1px
    classDef review fill:#dff5fc,stroke:#568999,color:#1f2937,stroke-width:1px
    classDef human fill:#e6f1ff,stroke:#6783a4,color:#1f2937,stroke-width:1px
    classDef report fill:#faeede,stroke:#957c57,color:#1f2937,stroke-width:1px
    classDef generation fill:#fdeddf,stroke:#9a795a,color:#1f2937,stroke-width:1px
    classDef main fill:#ebf4e2,stroke:#748862,color:#1f2937,stroke-width:1px
    classDef unchanged fill:#ffebe8,stroke:#a1736c,color:#1f2937,stroke-width:1px
    classDef rollback fill:#fdeddf,stroke:#9a795b,color:#1f2937,stroke-width:1px
    class A agent
    class B tests
    class C broker
    class D review
    class E human
    class F report
    class G generation
    class H main
    class S unchanged
    class R rollback
```

- 🛑 **Failures change nothing**: a failed build, failed test or declined
  override never creates a generation, so the running system stays as it was.
  Booting the previous generation is only for a deployed generation that later
  turns out to be broken.

## 🧱 What lives where

```mermaid
%%{init: {"flowchart": {"curve": "basis", "subGraphTitleMargin": {"top": 10, "bottom": 6}}}}%%
flowchart TB
    subgraph Repo["🌳 Git repository (single source of truth)"]
        N("📌 flake.nix + flake.lock<br/>pinned inputs")
        M("🏛️ modules/ and hosts/<br/>system policy")
        H("🏠 home/<br/>user apps and desktop")
        P("🩹 config/update-patches/<br/>patch catalog")
        AG("📋 AGENTS.md<br/>rules for agents")
    end
    Repo --> Build("⚙️ Nix build<br/>(reproducible)")
    Build --> Gen("📦 System generations<br/>(roll back any time)")

    classDef pins fill:#ffebe7,stroke:#a1736b,color:#1f2937,stroke-width:1px
    classDef policy fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef home fill:#ffebe4,stroke:#a07563,color:#1f2937,stroke-width:1px
    classDef patches fill:#f8efde,stroke:#917e56,color:#1f2937,stroke-width:1px
    classDef rules fill:#feede0,stroke:#9c785c,color:#1f2937,stroke-width:1px
    classDef build fill:#dff4fd,stroke:#57889b,color:#1f2937,stroke-width:1px
    classDef generation fill:#fdeddf,stroke:#9a795a,color:#1f2937,stroke-width:1px
    class N pins
    class M policy
    class H home
    class P patches
    class AG rules
    class Build build
    class Gen generation
    style Repo fill:#ebf4e2,fill-opacity:0.2,stroke:#748862,stroke-width:1px,stroke-opacity:0.6,stroke-dasharray:2 5,rx:14,ry:14
```

## ⏪ Rolling back

Recovery has three layers. They restore different things, so pick the one that
matches what broke.

- 🥾 **Boot an earlier generation**: every deployment adds a system generation,
  and the boot menu keeps the last 20 (weekly cleanup prunes older ones). A
  `phoenix-test` deployment does not change the boot default, so a plain reboot
  returns to the last `phoenix-switch`.
- 🌳 **Rebuild any past configuration from Git**: check out an older commit and
  build it. `flake.lock` pins every input, so the same commit produces the same
  system, as long as its sources can still be downloaded or are cached.
- 💾 **Restore files from backups**: selected data (documents, synced notes,
  code and the Firefox session) has encrypted, versioned
  [Rustic backups](modules/services/backup/README.md), taken daily and kept for
  28 days plus 8 weeks. The root and home filesystems use Btrfs, which allows
  snapshots, but no snapshot tool is set up yet (planned). Until then,
  anything outside those groups (app profiles, game data, downloads) has no
  older version to return to.
- ⚠️ **Config and data roll back separately**: generations and Git restore the
  system configuration, not the data that apps keep in your home folder or in
  `/var`. Booting an older system with newer app data usually works, but can
  occasionally fail, for example when an app has already migrated its database
  to a newer format. Then restore that app's data from a backup, or move
  forward to a fixed configuration instead.

---

## 🧭 Why Phoenix over Omarchy

[Omarchy](https://omarchy.org) (by DHH) is a popular
Linux distribution with AI agents built in. It is Arch-based, polished, and
ships launchers for Claude, Codex and other agents. Phoenix takes a different
path, focused on letting agents change the system **safely** (checked
December 2026, based on Omarchy's public docs):

- 🛡️ **Reviewed autonomy**: every agent deployment passes an AI security review
  of the exact diff before it goes live. I found no review or approval layer for
  agent changes in Omarchy's docs. Its agents act with the user's own rights.
- 🛂 **No root for agents**: Phoenix agents reach privileged actions only through
  a broker with a fixed command set and an AI review. A person approves only
  deliberate overrides of a blocked change.
- 🌳 **The whole OS in Git**: on NixOS the full system state is code, so every
  change is a commit with a reason and can be reviewed line by line. Omarchy
  keeps readable config files, but the system itself is still built up by
  package installs and scripts, which Git can only partly capture.
- ⏪ **Rollback tied to changes**: both can boot an earlier state. Omarchy uses
  Btrfs snapshots (Snapper) around updates, which can also cover files on the
  snapshotted filesystem. Phoenix generations roll back the system
  configuration only, but each one is built from an exact commit, so every
  rollback point maps to a reviewed change and can be rebuilt on a fresh disk.
  Phoenix also runs on Btrfs by choice, so snapshots for app data are an
  optional, planned addition. No snapshot tool is set up yet.
- 🏁 **Where Omarchy is ahead**: a ready-to-install ISO, polished defaults for
  everyone, and a large community. Phoenix is one person's workstation config.

| | Phoenix OS config | Omarchy | [Guix System](https://guix.gnu.org) | Plain NixOS |
| --- | --- | --- | --- | --- |
| Whole OS as code | ✅ | ❌ (config files on Arch) | ✅ | ✅ |
| Boot an earlier state | ✅ generations (Btrfs snapshots planned) | ✅ Btrfs snapshots | ✅ | ✅ |
| Agents preinstalled | ✅ | ✅ | ❌ | ❌ |
| Privileged broker for agents | ✅ | ❌ | ❌ | ❌ |
| AI review before deploy | ✅ | ❌ | ❌ | ❌ |
| Ready to install for anyone | ❌ | ✅ | ✅ | ✅ |

- 🐧 **Why declarative at all**: on a traditional distribution, the system
  state is the sum of every command ever run. A declarative system makes the
  full state reviewable, which is what makes it safe to let agents change it.
- 📦 **Why NixOS and not Guix**: both are declarative. NixOS has a much larger
  package collection and community, and Guix leaves out non-free drivers by
  default, which matters for NVIDIA hardware.
- 🧩 **Other NixOS agent projects**: tools like
  [Agentix](https://discourse.nixos.org/t/agentic-control-layer-for-nixos-that-proposes-patches-instead-of-mutating-directly/77419)
  let an agent propose patches for human approval. Phoenix adds the broker, the
  AI review gate and the test fixtures around that idea.

---

## ⚖️ Honest limitations

- 🖥️ **One machine, one person**: tuned for one NVIDIA workstation running
  Hyprland. Reusing it means adapting hardware files, user settings and some
  hardware-specific fixes.
- 📚 **Nix has a learning curve**: agents handle most of it, but debugging still
  benefits from Nix knowledge.
- 🔍 **AI review is a filter, not a guarantee**: it lowers risk from agent
  mistakes. It does not replace your own judgment or prove a change is safe.
- 🧱 **Sandboxing is still basic**: at runtime, agents rely on the sandboxes
  built into Claude Code and Codex. Stronger sandboxing for agents and apps is
  planned. Outbound network monitoring (OpenSnitch) records without blocking.
- 💾 **Rollback covers the system, not your files**: documents and app data
  need the separate [backups](modules/services/backup/README.md), which cover
  selected folders only. See [rolling back](#-rolling-back).
- 🔁 **Some changes need a reboot**: desktop and graphics changes are staged for
  the next boot rather than applied live.

---

## 🚀 Getting started

**Explore** (no install needed): read [AGENTS.md](AGENTS.md) and the
[operations guide](docs/OPERATIONS.md), or point your coding agent at this
repository and ask it what it can reuse.

**Reuse a module**: most features sit in self-contained folders under
`modules/` and `home/` with their own README and tests. Import the folder into
your own flake.

**Install on your own machine** (NixOS required, expect to adapt):

1. Boot the NixOS installer, partition the disks, then run
   `nixos-generate-config --root /mnt`.
2. Clone this repository and set your user name and checkout path in
   [`config/user.nix`](config/user.nix).
3. Copy `/mnt/etc/nixos/hardware-configuration.nix` into
   `hosts/metal/` and commit it. Review disks, encryption and drivers.
4. Install:
   `sudo nixos-install --root /mnt --flake /path/to/phoenix-os-config#metal`
5. After reboot, use `phoenix-build` and `phoenix-switch` for changes, or let
   your agent use the broker.

Full steps, including restoring private data: [recovery runbook](docs/RECOVERY_RUNBOOK.md).

---

## 🔮 Where it is heading

**Phoenix** stands for a system that can always be renewed instead of slowly
aging. Planned next steps:

- 📦 **App capsules**: each app gets its own sandbox and its own folder for
  everything it creates. Uninstalling moves the capsule to an archive, so the
  home folder stays clean.
- 🔐 **Zero-trust by default**: apps only see the files that concern them, and
  agents run in sandboxes wherever it helps.
- 🧹 **Cleanup tool**: one place to clear caches of archived apps, old system
  generations and similar leftovers.
- 🧩 **Reusable modules**: proven parts move into their own repositories, and
  this config becomes the integration layer.

Details: [VISION.md](docs/VISION.md).

---

## 📚 Documentation map

- 🛠️ [Operations guide](docs/OPERATIONS.md): current system, commands, layout
- 🤖 [AGENTS.md](AGENTS.md): rules for agents working in this repository
- 🛂 [Agent containment and deployment](modules/development/ai/agent/README.md)
- 🔄 [Automatic updates](docs/UPDATES.md)
- 🩹 [Patch catalog](config/update-patches/README.md)
- 🧱 [Module boundaries](docs/ARCHITECTURE.md)
- 🚑 [Recovery runbook](docs/RECOVERY_RUNBOOK.md)
- 🔮 [Vision](docs/VISION.md)
