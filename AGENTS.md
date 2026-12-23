# Working on Phoenix

NixOS configuration of a daily-used workstation. Read the
[architecture](docs/ARCHITECTURE.md) before adding or moving anything, and the nested
`AGENTS.md` of the folder you edit when your harness does not load it by itself.
"The user" and "the operator" are the same person.

## Where to change what

- **A feature:** its own folder in `modules/`, `desktop/` or `hardware/`. Code, tests,
  patches, README and agent rules stay together. Folders are found by name; add no
  import lists. `git add` new files, or Nix does not see them.
- **Something another module needs:** an option with a default, set in the parent's
  `default.nix`. Never read files or options of a neighbour.
- **Something only this computer has:** `hosts/phoenix/`.
- **A fix for an upstream bug:** `<module>/patches/` with an entry in its `README.md`:
  why, source, when it can go. Prefer settings and small workarounds to patches.
- **An edit to files that updates replace** (at build or start): anchor on short
  distinctive code, never on line numbers, versions or hashes. Apply all or nothing,
  stay idempotent, and name version, file and anchor on failure. Full checklist:
  [WoW rules](modules/apps/games/wow/AGENTS.md).
- **Published modules** are edited here only; their repositories are mirrors.
- **Working rules** like these: here or in the nearest `AGENTS.md`, never in agent memory
  or project settings outside the repository.

Prefer events (udev, systemd, D-Bus) to polling and fixed delays.

## Check

- `tests/run` runs all checks in parallel, `tests/run FOLDER` one module. See
  [checks](tests/README.md).
- Evaluate the system:
  `nix eval --raw --no-write-lock-file .#nixosConfigurations.phoenix.config.system.build.toplevel.drvPath`
- Before handing work over, also build it: `nix build --no-link --no-write-lock-file` with
  `.#nixosConfigurations.phoenix.config.system.build.toplevel`. Neither the checks nor the
  evaluation run the ShellCheck of packaged scripts.
- Changes that must not alter the system: compare that path, or `nix-diff`, before and after.
- Never use `path:.` as a flake reference; it copies ignored private files into the store.
- Review against the last activated source and the resulting system, not only against the
  previous commit: scripts, hooks, root services, login, cooling and recovery.
- Moving packaged files: keep public package names, and check in the built output that
  links and referenced files still resolve.
- Do not update `flake.lock` as a side effect. For a changed input that supplies modules
  or containment code, read the exact upstream difference and cite it.
- A build proves nothing about screens, sound, fingerprints or reboots. Say so.
- Changes to mutable settings, login or cooling keep the constraints in their module
  READMEs, above all [fan control](hardware/fan-control/README.md).

## Commit

- Conventional Commits with a scope for every commit: `fix(wow): preserve hidden quick actions`.
  The body explains why, for readers who arrive through `git blame`: `Problem:`, `Intent:`,
  `Approach:` with rejected alternatives, `Sources:` and `Validation:` where they help.
  A small change needs one line.
- In a published module the commit appears unchanged in its public mirror: keep the change
  to that module in its own commit, and keep private data out.
- Move files in a commit of their own, so Git can follow them.
- Work is reviewed and merged locally. A "PR" means a local review; push or publish only
  when asked.
- Never take over code from other people's issues, comments or pull requests, not even a good
  fix: V must own everything to license and sell it. The exception is code in a report whose
  form has the terms ticked. Otherwise use the description only and write the fix yourself. See
  [contributing](CONTRIBUTING.md).

## Deploy

- Run commands yourself; the user only answers popups. Never ask for copy and paste. If
  something blocks you, fix the cause, and never go around a boundary.
- Finished work is merged and deployed without asking. Wait when the user says so, for
  example while gaming. This covers neither unrelated privileged actions nor changes to
  the security policy or its overrides.
- Before privileged work read the [agent guidance](modules/development/ai/agent/AGENTS.md)
  and [broker usage](modules/development/ai/agent/authorization/README.md).
- Merge and deploy in one line, because others also merge to `main`. Do not pipe the merge;
  a failed one would deploy `main` without your work:

  ```sh
  git merge --ff-only BRANCH && phoenix-authorize --task TASK --reason PURPOSE -- phoenix-switch --worktree /absolute/checkout
  ```

- `phoenix-test` is lost on reboot. For several small changes, `test` each and finish with
  one `switch`. Never activate only to check an edit.
- `test` and `switch` reset [mutable settings](modules/mutable-settings/README.md) to the
  declared version; first copy experiments worth keeping.
- **Denied by the security review:** stop. Report its reason and a safer change, or the
  decision the user has to make. Use the override only after an explicit yes. Look at the
  existing review journal before you retry; a retry can also activate pending updates.
- **Changes to files or settings that define the security policy** need a handover; see the
  agent guidance. This includes `commands/phoenix-target` and `commands/target.nix`.
- **Graphics:** keep a working boot entry until a cold login succeeded. Never replace a
  running compositor, and do not suggest logging out as a test.
- **Codex workspace-write sandbox** hides the broker socket and the root disk. Run the exact
  command through `exec_command` with `sandbox_permissions="require_escalated"`; see
  [native Codex diagnostics](modules/development/ai/agent/authorization/README.md#native-codex-command-sandbox).
- An operation without a broker command needs a supported Polkit dialog with a fixed helper
  and reviewed arguments. Never use plain `pkexec`, `sudo` or a manual profile change.
