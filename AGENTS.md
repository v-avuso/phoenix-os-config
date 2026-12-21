# NixOS repository guidance

## Repository map and ownership

- Nix files describe current configuration. The [README](README.md) is the
  overview, the [operations guide](docs/OPERATIONS.md) covers current operation
  and the [vision](docs/VISION.md) describes future direction.
  Preserve cooling, authentication, and recovery constraints in the operational guides.
- Keep reusable component sources separate from NixOS/Home Manager wiring;
  deployment should reference those sources rather than maintain copies.
  Multi-file Nix modules use a named directory with `default.nix`, enabled by an
  import and minimal configuration; single-file modules may remain flat.
  See [module boundaries](docs/ARCHITECTURE.md) for repository layout.
- Keep agent policy and adapters under [agent containment](modules/development/ai/agent/README.md).
- Keep local dependency patch files under `config/update-patches/`. Record why
  each patch exists, where it applies, and the evidence required to retire it
  in the [patch catalog](config/update-patches/README.md).
- Build- or launch-time edits of files that routine updates replace must anchor
  on short distinctive code, never line numbers or version/hash pins; apply all
  or none, stay idempotent, and fail naming version, file and anchor. See the
  [WoW patcher rule](modules/apps/games/wow/AGENTS.md) for the full checklist.
- Read applicable nested `AGENTS.md` files before editing their subtrees when
  your harness does not load them automatically. For [WoW add-ons](modules/apps/games/wow/AGENTS.md),
  the [media pipeline](modules/apps/media/AGENTS.md), and
  [Typst publishing](modules/apps/documents/typst/AGENTS.md), read the linked
  guidance explicitly before editing, including any component guidance it names.
- Follow the [configuration state guide](docs/CONFIGURATION_STATE.md) for application ownership.
  Registered Caelestia/VSCodium experiments survive boot. Explicit `switch` and
  `test` reassert baselines. Promote reviewed settings to Nix beforehand.
- Keep [fan-policy reconciliation](docs/FAN_CONTROL.md) specialized and preserve hardware safety.
- Update current operation in the operations guide/recovery/state guides and future direction
  in VISION; component READMEs/design docs own local architecture and rationale.

## Working rules

- This file and the nested `AGENTS.md` files are the only home for working rules.
  Commit improvements here, not to agent memory or outside project settings.
  "The user" and "the operator" are the same person.
- Run commands yourself, including privileged ones through the supported approval
  flow; the user only answers the popup. Never ask them to copy-paste commands or
  output. If blocked, fix the cause durably. Only steps that the security guidance
  reserves for a human are exempt.
- Prefer event-driven solutions (udev, systemd, D-Bus) over polling and fixed delays.
- Prefer settings or small workarounds over patches that need upkeep.

## Local review and integration

- Use scoped Conventional Commit subjects for every commit, for example
  `fix(wow): preserve hidden quick actions`. Include a body with
  `Problem:`, `Intent:`, `Approach:`, and `Validation:` paragraphs. Record
  checks actually run and any remaining validation. Apply the same format
  when amending or rewording commits.

- This solo-maintainer project reviews and merges local branches into `main`.
  A request for a PR/change proposal means a local review unless the operator
  explicitly requests GitHub publication. Do not create GitHub PRs or push task
  branches without explicit remote-publication authorization.

## Orchestration

- For agents that spawn subagents or threads: one task per thread/subagent;
  never bundle unrelated work in one task. Each task uses its own
  worktree/branch and merges to `main` (fast-forward preferred), sequentially or in parallel; postpone the
  merge while `main` holds another task's unfinished changes. When tasks pile
  up, offer parallel worktrees or a sequential queue. Close a thread once its
  work is merged and documented. Gate deployment on the merge by chaining
  `git merge --ff-only BRANCH && phoenix-authorize ...` without piping the merge,
  since other threads also land on `main` and a failed fast-forward otherwise
  deploys `main` without the task. `set -e` alone did not stop a Claude Code
  shell call after a failed merge (2026-12-19).
- Relay the user's words losslessly compressed, only the relevant parts, plus
  your own conclusions; never forward raw voice transcripts. Keep
  context lean; refine `AGENTS.md` when the gain is significant.

## Configuration review and sources

- Review changes against the last activated source and resulting closure,
  including relevant scripts, locked inputs, activation hooks, root services,
  authentication, cooling, and recovery. Use the installed review boundary.
- For changed locked dependencies supplying modules or containment code,
  inspect the exact upstream implementation/diff and provide bounded source
  evidence.
- Do not silently update `flake.lock`.
- Before inspecting an offline NixOS root or working on an SSD migration, read
  the [storage migration guidance](hosts/metal/storage-migration/AGENTS.md).
- Git flakes omit untracked files: the coordinator stages only owned new
  files before combined checks.
- Never use `path:.` on this checkout: it copies ignored private task notes
  into the Nix store. Standalone fixtures must also use a Git-flake source
  or a vetted disposable source tree.
- When moving packaged sources or links, preserve public package identifiers and
  deployment contracts unless migration is in scope. Verify referenced files and
  relative link chains in Git-flake Nix-store sources and affected Home Manager
  outputs, including isolated subtree copies when packaging selects a subtree.

## Commands and validation

- User PATH provides `phoenix-target --info`, `phoenix-dry-build`,
  `phoenix-build`, `phoenix-gc`, `phoenix-test`, `phoenix-switch`, and `phoenix-boot`.
  `phoenix-rebuild --print <action>` previews the dispatcher command.
- `config/user.nix` owns `repoDirectory`; `PHOENIX_REPO_ROOT` overrides the
  checkout. Root UUID selects `metal|metal-4tb`; `PHOENIX_TARGET` can confirm
  that selection (or `vm`) but a mismatch fails closed.
- Evaluate metal with:
  `nix eval --no-write-lock-file .#nixosConfigurations.metal.config.system.build.toplevel.drvPath`
  Use the corresponding `vm` output when relevant.
- Check flake evaluation with:
  `nix flake check --no-build --no-write-lock-file .`
- For mutable settings, command, desktop, or security changes, run the
  appropriate focused fixtures from the [test index](tests/README.md).
- Run fast fixtures first; use disposable nixpkgs `runNixOSTest` VMs for real systemd,
  root UID, socket, activation and rollback semantics; see [VM fixtures](modules/development/ai/agent/tests/activation-runtime.nix)
  and [acceptance limits](modules/development/ai/agent/security-review.md). Prefer isolated trials to disruptive host experiments;
  VM passes do not establish host desktop, biometric or reboot acceptance.
- Nix download timeout/retry settings are daemon-restricted: untrusted builders'
  `--option` overrides are ignored. Configure the daemon and verify its installed
  settings; a boot-only deployment does not update the running daemon.
- Metal hardware configuration is tracked. VM hardware is a tracked
  placeholder; VM deployment requires a real reviewed snapshot.
  Evaluation does not establish bootability.

## Activation and privilege

- `phoenix-dry-build` evaluates a build plan; `phoenix-build` builds without
  activation. `test` activates now; `switch` activates and updates next boot;
  `boot` updates next boot.
- Merge and deploy requested features and fixes through the Phoenix pipeline by
  default, without asking or reminding the user to save mutable desktop settings.
  Hold when the user says so, for example while gaming (above all multiplayer) if
  a deploy could close or freeze the game. This does not authorize unrelated
  privileged actions, security-policy handovers or review overrides.
  Never activate merely to validate an edit.
- Bundle small changes from separate tasks into one generation: merge each to
  `main` and put it live with `test`, then run one `switch` once the batch is good.
  `test` alone is lost on reboot, so always finish the batch with a `switch`.
- A broker/review retry can activate all pending package updates. Inspect the
  running versus candidate desktop/compositor before retrying; prefer existing
  review journal evidence when sufficient. Coordinate disruptive live changes
  with the operator and preserve the running compositor/plugin ABI across reloads.
- Builds and headless checks do not prove physical GPU/session startup. Keep a
  working boot fallback and scoped graphics holds until recoverable cold-login
  acceptance; do not recommend logout as evidence that an untested upgrade works.
- Before privileged broker operations, explicitly read
  the [agent guidance](modules/development/ai/agent/AGENTS.md) and
  [authorization usage](modules/development/ai/agent/authorization/README.md).
  Use the broker's named diagnostics for OpenShell containment issues.
- For native harnesses, use `phoenix-authorize` (also installed as `ai-broker`)
  from an admitted local session, including Claude Desktop's local Code mode.
  Use the harness's supported command approval flow if needed. If PATH, socket
  access or caller admission fails, report the failed layer and follow the
  authorization usage guide.
- Native Codex workspace-write blocks host broker sockets and can hide the root
  UUID. Submit the exact authorized broker command (and host target diagnostics)
  through `exec_command` with `sandbox_permissions="require_escalated"` and a
  concrete justification. This is command-sandbox approval, not root authority;
  preserve broker review/authentication. See the
  [native Codex diagnostics](modules/development/ai/agent/authorization/README.md#native-codex-command-sandbox).
- Agents deploy through `phoenix-authorize --task TASK --reason PURPOSE -- phoenix-test
  --worktree /absolute/selected-worktree`; use `phoenix-switch` in that mapping
  for persistent deployment. Build/evaluate as the user first. The
  installed controller freezes source and gates activation on the installed policy.
  Git commits record proposed changes. The independent security review, a quick
  sanity check with hard caps on context, turns and cost, runs on the broker
  deployment path before activation when enabled. On `model-denied`, stop
  and report the review rationale and a safer change or the tradeoff needing an
  operator decision. Reassess the candidate before retrying and wait for explicit
  operator authorization before using the exact-state override. Switch updates
  the system profile and test leaves the boot profile unchanged.
- Human `phoenix-test`/`phoenix-switch`/`phoenix-boot` retain terminal
  `nixos-rebuild --sudo` authentication and progress. The pinned rebuild hardcodes
  sudo; `NIX_SUDO=pkexec` is unsupported, not an agent deployment workaround.
- For authorized operations not yet broker-mapped, use a supported native human
  Polkit flow with a concrete immutable helper and reviewed arguments. A rejected
  or unavailable review requires its explicit human fallback; never bypass that
  boundary with direct `pkexec`, sudo or a manual profile update.
