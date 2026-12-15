# Deterministic updates

## Intentions

- Refresh supported package sources without routine AI cost or interactive approval.
- Preserve unrelated work and enforce exact source/build binding before boot staging.
- Keep progress visible and failures diagnosable without unbounded logs or retries.

The runner prepares committed `main` dependency updates from the supported fixed
publishers. It defers when the checked-out branch differs or updater-owned files have local edits.
The protected controller validates publisher policy and immutable baseline/profile,
builds the submitted source and binds the resulting closure before boot staging.
The runner sends the exact matching installed source as `updateBase`; the
controller accepts only its current active or next-boot source and validates the
entire candidate against that source. This handles human `test` deployments that
advance runtime while leaving an older next-boot profile. Legacy clients without
the selector retain next-boot validation. Both installed identities are rechecked
before staging; a caller-supplied arbitrary store source is never an update base.
Routine updates from a matching baseline invoke neither AI review nor graphical
operator authentication. If neither installed source matches committed main,
the runner requests protected review of the frozen update candidate when security
review is enabled. The existing checkpoint, bounded reviewer and policy/toolchain
continuity checks apply before boot staging. A denial or reviewer error prevents
staging and appears in the update result.
An installed source may still contain manually deployed changes awaiting review.
Distribution updates can advance that source without approving those changes:
the controller preserves existing security checkpoints and publishes no new
approval unless the exact installed predecessor was already approved. The next
AI review therefore still covers the accumulated custom changes. The publisher,
source-diff, unchanged-authority and installed-binding checks remain mandatory.
Separate bounded distribution records authorize validated package tools for the
next review before reboot; they neither approve source nor evict review checkpoints.

`phoenix.target` binds the updater, installed deployment policy and controller to
one flake output. Both updater and deployment controller verify the stable root
filesystem UUID with the packaged `phoenix-target` before work/activation. Human
switch/boot commands use the same check. Unknown roots, stale installed targets
and conflicting `PHOENIX_TARGET` values fail closed; overrides cannot select the
other SSD. The updater uses its generated target, independent of that environment.
The 4 TB migration initially forces updates off. After acceptance, remove that
host override and install the reviewed committed source with explicit
`PHOENIX_TARGET=metal-4tb phoenix-switch`; verify the installed source/profile
baseline before allowing routine updates. See the
[migration procedure](../../../hosts/metal/storage-migration/README.md).

Source manifests preserve safe internal file symlinks, including the Typst adapter
and package compatibility links. Literal targets and modes must match the approved
baseline; routine updates cannot add or retarget links. See the shared
[source contract and old-validator recovery](../../development/ai/agent/source-manifest.md).

`phoenix-update` prints short preparation phases and forwards controller build
output as it happens, including Nix lock preparation diagnostics. Long-running
Nix preparation commands emit a heartbeat after 30 seconds without output. Its
final result is readable text; `phoenix-update --json`
selects machine-readable stdout (progress remains on stderr). Each run retains a
log in the updater state directory: the latest five logs, at most 5MiB each (compacted to the latest 4MiB), with
the final result pointing to its log. Build failures retain their stage, code and
bounded diagnostic tail in `last-result.json`.
Policy failures also journal one bounded JSON summary (at most 1000 characters)
and retain it in the updater result and failed candidate's reason. It identifies
the failed check, relevant input/revision or up to five unexpected source paths.
Publisher lookup errors include exit status and a safe failure category; suspected
DNS/network/TLS/HTTP categories are hints, not proof. Raw command output and
credentials stay out of the controller audit log. Build output remains in the
bounded updater log with its retained diagnostic tail. Unknown exceptions retain
the check name and a static category rather than echoing arbitrary exception text.
Publisher heads are resolved with `nix flake prefetch`, which realizes the source
in the store; `nix flake metadata` may leave it only in Nix's Git cache.

With `signCommits = true` (default) the update commit is signed with the operator's
SSH signing key from `config/user.nix` and the operator is its committer, so GitHub
shows it as Verified and a signed-commits ruleset accepts it. The author stays
`phoenix-updates@localhost`, which branch cleanup relies on. The service reads the
key read-only, so it must run as the operator (`updaterUser`, the default).

The latest failed committed candidate remains until the next run under `codex/updates/` with its
commit, branch and failure details in `failed-candidate.json`. Temporary worktrees
are removed. A later failure replaces that retained candidate; successful staging
clears it. At startup, before baseline and network checks, cleanup removes obsolete
service-authored candidate branches, including the previous failed candidate.
Failure diagnostics remain available even after its branch is removed. Branches
checked out in worktrees and candidates awaiting staged integration are preserved;
`cleanupBranches = false` disables branch collection for debugging. Existing
unchanged-candidate retry limits still apply; retention does not authorize staging
or bypass current baseline checks.

Temporary deferrals return success. If the same deferral reason persists for at
least 24 hours, `deferral.json` records its age and the result reports
`attentionRequired=true` with an actionable human message. That run exits with
failure so scheduled failure notifications also flag stalled updates. A changed
reason starts a new interval; a non-deferred result clears the interval.

Source and serialized JSON capacities are shared with deployment through
[transport.json](../../development/ai/agent/transport.json): 4MiB content and 32MiB
wire data. This allows JSON escaping without changing the separate AI input budget.
Capacity failures report `stage=source-transport` and
`code=source-capacity-exceeded` or `wire-capacity-exceeded`.

Run the disposable fixtures from the repository root with
`python3 modules/services/updates/tests/update-runner.py` and
`python3 modules/development/ai/agent/tests/agent-deployment.py`; no activation occurs.
The isolated `tests/notification-runtime.nix` factory takes `pkgs` and the actual
evaluated notifier `serviceConfig`. Its VM checks that the session socket remains
usable while adjacent runtime files stay hidden; it does not prove desktop delivery.
