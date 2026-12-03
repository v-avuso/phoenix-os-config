# Shared task history handoff

Technical documentation; user setup and testing: [USER_GUIDE.md](USER_GUIDE.md).

The integration stays in the existing separate-history mode until an explicit
cold handoff publishes readiness. Before readiness, reviewed Native entry points keep their original locations. Do not enable sharing while it owns this conversation.

## Upstream layout

Codex 0.160 supports `sqlite_home` and `CODEX_SQLITE_HOME`; configuration takes
precedence over the environment. `CODEX_HOME` independently owns rollouts and
cross-process writer locks. Both clients must see the same absolute rollout
paths and the same lock directory; SQLite sharing alone is insufficient.

The always-present Native history wrappers and readiness-aware sandbox launcher use `/home/v/.codex` as
`CODEX_HOME` and a credential-free SQLite directory under
`~/.local/state/phoenix-openshell/history`. The sandbox's canonical `.codex`
parent remains private image state. Only Native `sessions`, `archived_sessions`,
`thread-writer-locks`, and shared SQLite are bound. Native authentication,
configuration, desktop/browser profiles, and OAuth refresh ownership stay
separate. Both sandbox transports receive the same location settings.

`history-runtime.py` validates the exact marker locations, known database names,
required database/rollout paths, and rejects Native `sqlite_home` overrides.
Read-only `config.toml` may link to a central/Nix-managed regular file; parsing is
bounded to 1 MiB. History directories, databases, readiness and staging remain
strictly non-symlinked. Dangling/nonregular config inputs fail explicitly.
Codex 0.160's exact `.sqlite-maintenance.lock` is a regular non-symlink runtime
coordination file in the SQLite home, not a database; it is accepted there but
never backed up or migrated. `inspect_layout(config)` provides the same read-only
config/layout validation before the cold window, without inspecting chat contents
or claiming stopped writers. Actual preflight/apply always enforce the writer gate.
Missing/invalid readiness after publication fails closed instead of starting
blank history. Reviewed Native clients and sandbox transports have a host parent
holding the shared lifecycle flock; runtime descriptor sanitation cannot drop it.
Cold enable/recovery require the exclusive nonblocking lock. A staging directory
also blocks reviewed entry points after an interrupted handoff.

## Explicit cold handoff

1. Exit every Native and sandbox Codex process in a coordinated handoff.
   `codex-history-enable` defaults to a database-read-only cold preflight and refuses
   same-user Codex processes, symlinked history paths, unknown SQLite families, conflicting
   targets, missing history directories, and configuration overrides.
2. Run `codex-history-enable --apply` only while clients are stopped. Python's
   maintained SQLite backup API reads each allowlisted Native database through
   a read-only URI, including its committed WAL data. The helper verifies the
   backups, flushes the prepared tree, and atomically publishes the directory
   with its readiness marker. It rechecks processes before each backup and before
   publication. Original Native databases remain intact as recovery; no database
   schemas or rows are merged. Failed preparation cleans only its own staging
   tree and leaves source databases intact.
3. Restart both clients and verify listing, resume, archive/unarchive, and
   same-task writer exclusion. The new sandbox revision retains the old container
   unchanged. Existing Native tasks and all future sandbox tasks use the shared
   store. Old sandbox tasks remain in their retained containers; they are not
   silently imported or claimed available in the shared list.

The process check and lifecycle lock cover the reviewed launchers; they cannot
seal arbitrary direct invocations of an old executable. Keep clients stopped
through publication. A crash can leave `history.preparing`; it deliberately
blocks new clients until an administrator reviews/removes that unpublished
staging directory. `codex-history-enable --recover-staging` performs that recovery
only while cold, validates owned private staging directories and pinned filenames,
and removes only unpublished staging. Sources remain unchanged. Do not delete a
published root to retry migration: preserve it and recover validated readiness.
Disabling GUI sharing does not reverse this history handoff.

`history-plan.py` optionally inventories only allowlisted path metadata for
retained homes. It reads no database, credential, or rollout contents and changes
nothing. Preserve retained sandbox databases as well as rollouts: sidebar
metadata, attachments, goals, queued work, and paginated history may not be
reconstructible from rollout files.

## Bounded live GUI-sharing trial

The original trial used a sharing-OFF recovery closure and a temporary sharing-ON
configuration. Its primary workflow was accepted, and this repository now enables
sharing on `main`. See [the recorded acceptance](HANDOFF.md) for the scope of the
trial. Use reviewed current source for any new trial.

For a new trial, prepare the candidate and a compatible fallback closure before
closing clients. Verify their history and GUI wrappers, retain a native operator
terminal, and inventory old sandbox-only state with the metadata-only planner.
Close Native and sandbox clients normally before a cold handoff. Use the reviewed
deployment boundary for temporary activation and verify the reported active
closure. Check restore, pins and saved chats, Keep current, and Close and switch
with upstream cancellation honored. Verify a saved continuation from both modes.

If recovering with sharing disabled, close all GUI and CLI clients normally and
deploy the reviewed fallback. Verify the active closure and reopen its reviewed
Native wrapper. Keep `history/ready.json`, shared SQLite plus WAL/SHM, and Native
rollout and lock directories intact. Native GUI and CLI still use shared SQLite
whenever readiness is present. Use one GUI at a time during recovery. The
original Native databases are pre-handoff snapshots and become stale after shared
writes. Never restore them over the shared store, delete readiness, or rerun
`--apply`. The cold `--recover-staging` helper applies only to unpublished staging.
Repairing published readiness or reversing the history layout needs separate review.

## Why upstream, not an importer

No maintained database merge CLI exists in the pinned version. Startup backfill
returns immediately once the existing database's `backfill_state` is complete,
so adding rollouts does not guarantee discovery. A custom SQL merger would own
schema evolution, duplicate identities, paginated history, side tables, and crash
recovery. This bounded integration uses upstream location settings and SQLite's
backup operation. Legacy sandbox migration remains a separate reviewed recovery
operation; revisit when a maintained migration/export API exists or a concrete
task requires recovery.

Project-level `sqlite_home` overrides are unsupported in this bounded iteration:
upstream configuration can outrank the environment. Native home/profile settings
and explicit CLI overrides are rejected; project settings need separate review
before enabling sharing.

Bounded source evidence in exact 0.160: `core/src/config/mod.rs` resolves SQLite
precedence; `state/src/sqlite.rs` defines six database names;
`rollout/src/writer_lock.rs` coordinates writers under `CODEX_HOME`;
`rollout/src/state_db.rs` gates backfill; `app-server-protocol/src/protocol/v2/thread.rs`
defines explicit-path resume; `thread-store/src/local/mod.rs` tests explicit-path
resume against a stale SQLite path.


## Shared GUI gate and disposable acceptance

`phoenix.agent.gui.sharedState.enable` is default off. Its host GUI guard holds
an exclusive cross-variant lock plus the shared history lifecycle lock; it
validates readiness before launching either frontend. Native executable,
session-restoration and desktop/new-window entry points use the same wrapped
package. Sandboxed entry points use the same guard before their private-profile
launcher. Direct old/unwrapped executables remain outside this guarantee.
The prepared owner adapter restores same-variant windows, uses the existing
new-window callback, and forwards one bounded Codex link through the existing
Electron second-instance event and upstream argument queue. The menu adapter tags
the unique semantic action without pinning generated variable names or rewriting
callback bodies. Cross-variant switching offers Keep current or ordinary
Close and switch; upstream active-work cancellation remains authoritative.
Permission preference adapters discover semantic owners independently of generated
asset hashes, while accepting only reviewed resolver/reconciliation logic. Unknown
logic stops packaging rather than weakening restricted chat policies.
Installed/live GUI acceptance remains pending; see [limits and usage](README.md#shared-desktop-state-opt-in-gui-acceptance-pending).

`tests/agent-gui-state.py` checks readiness, exclusion, lock retention despite
child FD closure, failure cleanup and synthetic atomic pin replacement. The
optional `tests/agent-history-0160.py --bwrap /absolute/bwrap --codex /absolute/codex`
uses installed 0.160 app-server in network-isolated disposable namespaces. It
reads/resumes a synthetic upstream-format rollout from native and private-parent
worker views, creates a persisted worker fork and reads/resumes it from a fresh
native view. It requests no model turn and reaps all processes. This establishes
local format/path compatibility, not actual OpenShell, retained auth or GUI/model
acceptance. A representative real trial must check existing and newly saved chats,
pins, permitted workspace resume, native fallback with OpenShell unavailable, and
contained CLI denial of native credentials/personal files before enabling daily use.
