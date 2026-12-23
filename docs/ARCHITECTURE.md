# Architecture

A folder is a module. Everything a feature needs lives in it: code, tests,
patches and documentation. That keeps a feature easy to understand, to remove, to
work on in parallel, and to publish on its own.

## Where things go

| Folder | Contents | Used by |
| --- | --- | --- |
| `hosts/<name>/` | One computer: generated hardware file, monitors, device addresses, choices | `nixosConfigurations.<name>` |
| `modules/` | System services and applications | every host |
| `desktop/` | The Hyprland desktop | hosts that import `desktop` |
| `hardware/` | Fixes for one specific device | hosts that name the device |
| `commands/` | The `phoenix-*` commands | every host |
| `config/` | User identity, held packages, list of published modules | everything |

## A module

```text
desktop/kando/
├── home.nix      user half (Home Manager)
├── default.nix   system half (NixOS)
├── README.md     what it does and how to use it
├── AGENTS.md     rules an agent would otherwise get wrong, if any
├── checks        test commands, one per line
├── tests/
└── patches/      with a README.md: why, source, when to remove
```

Only one of the two halves is needed. **Adding a folder is enough:** modules and
their checks are found by name, so two people adding modules never edit the same list.
To remove a module, delete its folder and the lines that name it in the parent's
`default.nix` or the host.

## The rules

1. **Know nothing about neighbours.** A module never reads a file outside its
   folder or an option of another feature. What it needs is an option with a
   sensible default.
2. **The parent connects.** Values that come from another module are set in the
   parent folder's `default.nix`. [`desktop/default.nix`](../desktop/default.nix)
   connects all desktop modules, so that file shows every dependency.
3. **The host decides.** Anything that differs between computers belongs to
   `hosts/<name>/`: monitors, device addresses, choices. Most modules are simply on;
   give one an `enable` option when a computer needs to go without it.
4. **Tests come along.** `tests/run` finds every `checks` file.

`tests/architecture.py` checks these rules, and lists the few exceptions with reasons.
The [agent module](../modules/development/ai/agent/README.md) has its own structure,
because the installed deployment policy refers to its paths.

## Published modules

A module that is useful on its own can also have its own repository. It is a
**mirror**: people can use, watch and fork it, while all work happens here.

- **One commit, one push.** `commands/phoenix-push` pushes Phoenix and every mirror.
  It derives a mirror from Phoenix's history, so no second commit exists.
- **Full history.** Commits keep their message, author and date, also from before the
  module moved. Each one names its signed original here (`Phoenix-commit`), because a
  signature cannot survive the export. A commit that also changed other parts of Phoenix
  says so. A module whose early versions should stay out sets `start`: its history then
  begins with that commit.
- **Stable hashes.** The same history always gives the same commits, so a mirror
  only moves forward. If something was committed there directly, or a private e-mail
  address appears anywhere in the history, the push stops.
- **To prepare one,** add it to [`config/published-modules`](../config/published-modules)
  and look at the result with `commands/phoenix-push --export NAME DIRECTORY`.
  Read every old version there, not only the current files: examples, names, addresses.
  List what others made, with its licence, and check that it fits the licence of the module.
  Without a `url` nothing is published. Its README must make sense without Phoenix,
  name its status, and say that development happens here.

Submodules were rejected: every change would need a commit in the module, a second
one here for the new version, and a push for each.

## A computer

`commands/phoenix-new-host NAME` describes the computer it runs on: disks and boot
modules from `nixos-generate-config`, monitors from Hyprland. The result is committed
and reviewed like any other change. Reading the hardware during each build would be
shorter, but a build could then change without a commit.

The `phoenix-*` deploy commands and the agent gatekeeper recognize only the Phoenix PC so
far. On another computer use `nixos-rebuild switch --sudo --flake .#NAME`.
