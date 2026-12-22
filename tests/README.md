# Checks

```sh
tests/run                      # everything, in parallel, in under a minute once built
tests/run desktop/kando        # one module, or any folder or path
tests/run --list               # what would run
```

Every module lists its test commands in a `checks` file, one per line, run from the
module's folder. Python, Node, Lua and a few tools are provided; `nix shell` in the line
adds others. Nothing here activates a system or changes live settings. Nix sees only files
that Git knows, so `git add` new ones first.

A skipped test or a Nix function that nobody called counts as failed. A test that needs a
window, a VM or an installed app stays out of `checks`, and a guide of its module says how
to run it by hand.

- **Whole system:** `nix flake check --no-build --no-write-lock-file .` evaluates, and
  `phoenix-build` builds. A successful build does not prove that it starts.
- **Architecture:** [`architecture.py`](architecture.py) keeps modules independent, patches
  explained, links working and every test either listed or documented.
- **Real services, root and rollback:** use a disposable `runNixOSTest` VM, for example
  [the activation tests](../modules/development/ai/agent/tests/activation-runtime.nix).

Screens, sound, fingerprints, real mouse buttons and reboots need a person:
see [after a larger desktop change](../docs/OPERATIONS.md#after-a-larger-desktop-change).
