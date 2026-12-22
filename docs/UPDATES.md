# Automatic updates

## Policy and cost

- **Routine AI cost: zero.** Updates from an installed baseline use Nix, Git and deterministic controller checks. They do not invoke the AI reviewer, scan every upstream source with an LLM, or require approval. Explicit agent deployments use the installed protected diff-based reviewer; human Phoenix commands retain terminal sudo authentication.
- **Distribution trust:** Stable NixOS and tested `nixos-unstable` channels supply package maintenance. Known-vulnerability evaluation remains enabled. This is neither a comprehensive CVE scanner nor a malware detector; no custom quarantine/security fast lane is maintained.
- **Fresh applications:** Firefox and everyday Codex CLI use unstable because they are deeply and frequently used. Community desktop follows checked stable publisher releases. Shared unstable also supplies compatible desktop dependencies; it can change more than these two applications. Explanations live in `config/updates.json` and package declarations.
- **Control plane:** The protected reviewer CLI has its own deliberate pin (exact release binary and hash) in `agent/reviewer-claude.nix`; routine and everyday CLI updates do not change it. Updating the pin needs a reviewed handover.
- **Release lifecycle:** Supported-release upgrades remain deliberate. Following the same stable branch indefinitely does not extend its support lifetime. Keep rollback generations.

## Scheduling and Git

- **Defaults:** `services.phoenixUpdates` uses `baselineHour = 21`, `intervalHours = 24`, `sourceBranch = "main"`, `cleanupBranches = true`. Hours are local time; the interval must divide 24. Six hours yields 03:00, 09:00, 15:00, 21:00. Persistent systemd scheduling catches up once after downtime; it does not wake the computer.
- **Isolation:** Prepare from the committed configured branch in a private timestamp-named `codex/updates/YYYYMMDD-HHMMSS` worktree. A different checked-out branch defers the run. Uncommitted unrelated edits are preserved; dirty updater-owned files, busy Git indexes and changed HEAD defer publication.
- **Source boundary:** When the committed source matches the running or staged source, the updater selects that exact source and the controller validates the candidate against it. This includes a `test` deployment newer than the next-boot profile. If neither source matches and deployment security review is enabled, the controller reviews the full frozen candidate containing committed configuration and refreshed pins. The same source and closure must pass review and build before boot staging. Disabled or unavailable review cannot authorize that path.
- **Outstanding security review:** A manual deployment can provide the installed update baseline without becoming a security approval. Updates from that baseline remain automatic and publish no security approval unless the exact predecessor was already approved. The next AI review still includes the accumulated custom changes. Do not use `phoenix-review-trust-active` merely to unblock routine updates when those changes must remain unreviewed.
- **One commit:** Successful integration advances the target branch by one `chore(updates): update service - refresh supported package sources` commit, without a merge commit, history rewriting or force push. This marks routine maintenance rather than implementation of the service. Existing history is retained. Unchanged runs create no commit. Only `flake.lock` and satisfied removals in `config/updates.json` are updater-owned.
- **Cleanup:** Delete completed/discarded candidate branches; keep pending integration and the latest failed committed candidate. `failed-candidate.json` records its exact branch, commit and diagnostics; a later committed failure replaces it. Set `cleanupBranches = false` to preserve all candidates. Unrelated branches are never deleted.
- **Dirty checkout:** Unrelated staged/unstaged edits are preserved and can coexist with an update. Local changes to `flake.lock` or `config/updates.json` defer a new run; changes to files the candidate modifies also block integration. The updater never commits your edits.
- **Main advances before submission:** A new commit invalidates the candidate’s original HEAD. The run defers and starts from the new committed branch on retry. Local edits stay in the original checkout.
- **Main advances during building/staging:** Boot staging may succeed before the final Git check. Failed integration is explicitly `staged-pending-integration`; `pending.json` and its candidate branch remain. The next run integrates only if HEAD is still the original commit and affected local edits are resolved. If HEAD advanced, it defers until current committed work is manually deployed; that newer deployment supersedes the pending candidate and allows a fresh update.
- **Conflict handling:** No automatic rebase, merge-conflict resolution, stash, reset or AI invocation. Git index locking, two-tree checkout and compare-and-swap protect concurrent work. Temporary contention retries later; changed committed configuration needs the deliberate deployment above. A candidate already staged but awaiting Git integration requires manual reconciliation if main advanced.
- **Branch limits:** Existing development branches do not inherit updated main automatically. Merge/rebase before building them. `phoenix-switch` from the updated branch activates its pins and replaces the next-boot profile; `test` does not replace that profile. Restart applications to use new binaries; some changes need reboot. Boot staging alone does not patch running software.

## Central exceptions

- **Graphics recovery holds:** `hyprland` retains the accepted 0.56.2 compositor,
  portal, overview and IPC packages. `linux_latest` selects Linux 7.3.7 for
  the checked Wi-Fi backport. Metal rebuilds the accepted NVIDIA 595.99.02
  module for that kernel. See [desktop safety](../modules/desktop-base/README.md).
- **Desktop compatibility hold:** Native/Sandbox remain at 26.1021.22027 while the
  Phoenix lifecycle, shared-control and permission adapters are ported to the
  26.1027.51404 bootstrap-chunk layout. System, browser and CLI updates continue.
  Remove the exact paired hold only after both desktop packages build and their
  scoped adapter/consent checks pass; there is no automatic expiry.
- **Location:** `config/updates.json` groups `holds` and updater-managed `patches`. Policy entries reference direct child files under `config/update-patches/`. The [patch catalog](../config/update-patches/README.md) also covers fixes wired in owning modules.
- **Identifiers:** Simple top-level Nixpkgs attributes, e.g. `kando`; `codex-cli` maps to `codex`. Firefox/Codex CLI observe `packageSources`; other entries observe stable `nixpkgs`; ordinary entries cannot expire against an unrelated unstable version. Community desktop has its separate two-input hold adapter; arbitrary desktop patch recipes are not supported.
- **Holds:** `pin` is a full immutable Nixpkgs revision, `reason` explains the regression, `resumeAtVersion` is the first acceptable stable numeric version. Null/omitted means indefinite; never invent a future version. A hold pins the named package, not the entire channel. Kando retains its existing 2.3.0 adapter requirement.

```json
"holds": {
  "firefox": {
    "pin": "<reviewed 40-character Nixpkgs revision>",
    "reason": "Regression; upstream expects the fix in version 150.0",
    "resumeAtVersion": "150.0"
  }
}
```

- **Temporary fixes:** Append patches to the upstream derivation; keep existing patches and packaging. Reusable archive extraction defaults are inappropriate across unrelated packages. Use an exceptional custom recipe only when upstream packaging cannot express the workaround.

```json
"patches": {
  "thunar": {
    "reason": "Temporary bug fix pending upstream release",
    "patchFiles": ["config/update-patches/thunar-fix.patch"],
    "removeAtVersion": null,
    "source": "nixpkgs"
  }
}
```

- **Expiry:** The updater removes entries only when a verified numeric upstream version meets the threshold and the candidate passes checks/build/staging. Unknown or prerelease versions retain exceptions. A patch stays while its package has an unreleased hold. The updater leaves source files in place. Remove retired files and catalog entries in a normal follow-up change.
- **Limits:** A version threshold records an expected fix, not proof that the bug is fixed. Review indefinite entries when upstream resolves them. Old held revisions may lack later vulnerability flags.
- **Desktop holds:** `pin = { "native": "<revision>", "sandbox": "<revision>" }`; deliberately update both corresponding lock pins when adding a downgrade. Evaluation rejects mismatches. Do not hand-edit NAR hashes; use Nix input overrides with `--output-lock-file flake.lock`.

## Operations and implementation

- **Deployment reviewer:** The protected diff-based reviewer handles catch-up candidates and explicit broker deployments. Catch-up review uses the existing limits of two controller model invocations and 128 KiB of context per candidate. An unchanged failed candidate backs off for a day. Denials report the reviewer’s summary. Security-authority changes require the separate administrator handover, and toolchain changes require an existing protected approval or distribution receipt. See [review usage](../modules/development/ai/agent/security-review.md).
- **Inspect:** `systemctl status phoenix-updates.timer`, `journalctl -u phoenix-updates.service`, `/var/lib/phoenix-updates/last-result.json`. `phoenix-update` runs an immediate serialized check, prints preparation phases and streams Nix diagnostics with a heartbeat during long commands. Its final result is readable; `--json` selects JSON stdout with progress on stderr. The result names a retained log (latest five, at most 5MiB each). Build failures report the actual stage/code and a bounded diagnostic tail. Scheduled failures notify the desktop through its session bus socket; private home data remains hidden.
- **Persistent deferrals:** Repeated deferral for the same reason over at least 24 hours returns an attention-required failure so scheduling cannot report success indefinitely. A new reason starts a new interval; non-deferred results clear it.
- **Checks:** Exact-head Community publisher CI and stable payload validation; known-vulnerability Nix evaluation; unprivileged build; immutable source/closure binding; root baseline/profile rechecks. Missing Community checks retain that group while channel updates can proceed. Unchanged failed candidates back off for a day.
- **Download stalls:** The shared Nix daemon uses a 30-second idle download timeout and three attempts, through Nix's native transfer/resume handling. This replaces five-minute idle waits repeated at unchanged offsets; it does not bound a whole build or a download that continues making progress. A persistent cache outage still fails the update visibly. The cache, signature checks, HTTP protocol and concurrency retain their defaults. These restricted settings belong in `modules/base/default.nix`: command-line overrides from the untrusted deployment builder are ignored. Installing the daemon configuration requires `switch`/`test`; staging only for next boot does not change the running daemon. See the [Nix 2.34 settings](https://nix.dev/manual/nix/2.34/command-ref/conf-file.html#conf-stalled-download-timeout).
- **Permissions:** The automatic action stages next boot only; it cannot supply a command, closure or verdict, reboot, or garbage-collect. Explicit agent configuration changes use `ai-broker` deployment review; human Phoenix commands retain terminal sudo. Rejected or unavailable review requires deliberate human escalation, never automatic override. Git commands use sanitized metadata to prevent inherited hooks and filters.
- **Upstream comparison:** Stock `system.autoUpgrade` supplies scheduling and direct rebuild/update/commit flags. Its systemd unit can be extended without patching upstream, but a pre-hook alone cannot coordinate isolated preparation, conditional exceptions, protected deployment and safe checkout publication. The small adapter reuses systemd, Nix lock/build operations and Git integration; it does not implement an advisory framework.
- **Validation:** Focused updater/controller fixtures cover dirty Git, source/publisher rejection, exception expiry, boot-only activation and no reviewer invocation. Full-host evaluation/build and a real service run are separate checks; mocks alone do not establish deployment success.

## Activation recovery

- **Older symlink validators:** The updater and protected deployer share the [frozen-source contract](../modules/development/ai/agent/source-manifest.md). An installed validator that rejects an already active source's legitimate links requires the documented, explicitly approved one-time native recovery. Preserve source checks and review policy; the schedule needs no change.
- **Caelestia CLI builds:** Phoenix exports upstream's existing Hatch VCS version in the standard `preBuild` hook. This preserves builds from immutable Git-free sources when newer nixpkgs keeps the legacy declaration as a non-exported shell variable; the upstream value remains authoritative. `desktop/caelestia/tests/caelestia-cli.nix` builds the real wheel and import checks.
- **Quickshell compatibility:** The nested flake input pins upstream `5d5d498`, the single commit after the shell's locked `41651d7` that fixes Qt 6.12 MOC compilation. Keep the shell's upstream packaging and feature selection; revisit this pin when the shell advances its Quickshell dependency beyond that fix. See [upstream issue 1235](https://github.com/quickshell-mirror/quickshell/issues/1235).

- **ClamAV:** Signature downloads are timer-driven (two minutes after boot and hourly, with missed calendar checks caught up). They are not a required activation job. Existing databases/scanners remain usable while offline; first-install recovery starts scanning after a successful download.
- **Retries:** FreshClam failures retry after five minutes, capped at three starts within thirty minutes; the hourly timer permits later recovery. Keep failures visible rather than marking network errors successful. No AI or database deletion is involved.
- **Controller refresh:** Changed deployment units reload gracefully after their active request/response, then systemd starts installed code/settings. This avoids killing the controller during its own deployment. Older controllers require one authenticated restart when adopting this mechanism; thereafter no manual restart is expected.
- **Switch result:** A failed auxiliary service can make the command return nonzero even after configuration/profile activation. Inspect the running system, next-boot profile and failed unit before assuming rollback or repeating the whole switch.
