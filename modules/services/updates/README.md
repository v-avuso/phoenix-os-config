# Automatic updates

Every evening the computer refreshes its packages, builds the result and prepares it
for the next boot. It never restarts anything, never touches unfinished work, and
costs no AI usage.

## What happens in a run

1. **Prepare:** a private worktree takes the committed `main` and newer package
   sources: stable NixOS, `nixos-unstable` for the few applications that should be
   fresh, and the community Codex desktop after its publisher's own checks passed.
2. **Check:** known vulnerabilities, unexpected source changes, and a full build.
3. **Stage:** the protected controller verifies source and build, and selects them for
   the next boot. Until then the old generation stays one menu entry away.
4. **Commit:** `main` advances by one signed commit that contains only `flake.lock`
   and expired entries of `config/updates.json`.

Claude Desktop follows afterwards [on its own](../../../desktop/claude-desktop/README.md#updates).

An unchanged day creates no commit. A failure changes nothing and shows a notification.

## Use

- `phoenix-update` runs it now and shows progress; `--json` prints a machine-readable result.
- `systemctl status phoenix-updates.timer` shows the next run;
  `/var/lib/phoenix-updates/last-result.json` the last result and the path of its log
  (the latest five are kept, at most 5 MiB each).
- Restart programs, or the computer, to use the new versions.

| Option of `services.phoenixUpdates` | Default | Meaning |
| --- | --- | --- |
| `enable` | `false` | Run on a schedule |
| `baselineHour`, `intervalHours` | `21`, `24` | Local time; the interval must divide 24. A missed run is made up once |
| `sourceBranch` | `main` | Branch that receives the updates |
| `signCommits` | `true` | Sign with the user's key; the author stays `phoenix-updates@localhost`, which cleanup relies on |
| `addons` | `false` | Also update Firefox add-ons and editor extensions |
| `cleanupBranches` | `true` | Remove finished `codex/updates/…` branches; other branches are never deleted |

## Add-ons

With `addons`, the sources of the Firefox add-ons and VSCodium extensions are updated too.
Each is built on its own first. If that fails, or its publisher cannot be reached, it stays
at its old version, everything else is updated, and a notification says so. The
[deployment policy](../../development/ai/agent/routine-update.py) must accept both sources
before you turn it on; until then it would reject the whole update. Aloud is pinned by hand
in the [Firefox module](../../apps/firefox/home.nix) and is not covered.

## Your work comes first

- Unrelated changes in the checkout stay as they are, staged or not.
- A run is postponed when another branch is checked out, Git is busy, or `flake.lock`
  or `config/updates.json` have local changes. The same reason on the next day counts as
  a failure, so nothing stalls silently.
- If `main` moves while a run is building, the update may be staged but not committed
  (`staged-pending-integration`). The next deployment of `main` resolves that. Nothing is
  rebased, merged, stashed or reset.
- Other branches do not receive updates; rebase them before you deploy from them.

## Holds and temporary fixes

[`config/updates.json`](../../../config/updates.json) keeps a package back or patches it
without a module of its own.

```json
"holds": {
  "firefox": {
    "pin": "<40-character Nixpkgs revision>",
    "reason": "Regression; upstream expects the fix in version 150.0",
    "resumeAtVersion": "150.0"
  }
},
"patches": {
  "thunar": {
    "reason": "Temporary bug fix pending upstream release",
    "patchFiles": ["config/update-patches/thunar-fix.patch"],
    "removeAtVersion": null,
    "source": "nixpkgs"
  }
}
```

- **Names** are top-level Nixpkgs attributes; `codex-cli` means `codex`. Firefox and
  Codex CLI follow unstable, everything else stable.
- **Expiry:** the entry is removed once that numeric version is reached and everything
  builds. `null` means until removed by hand. Never invent a version; enter one only
  after checking that it contains the fix. A patch stays while its package is held.
- **Risks:** a hold also holds back security fixes.
- **Codex desktop** holds take a pair: `"pin": { "native": "…", "sandbox": "…" }`,
  together with the same revisions in `flake.lock`. Use Nix input overrides with
  `--output-lock-file flake.lock`; never edit hashes by hand.
- **Current reasons** are in the file. The graphics hold is explained in
  [desktop safety](../../desktop-base/README.md).

## What makes it safe

- **Bound to what is installed:** the update must start from exactly the source that is
  running or staged. The controller checks this itself and again before staging.
- **AI review only for your changes:** a normal update needs no review and no approval.
  If `main` contains commits that were never deployed, the whole candidate goes through
  the same [security review](../../development/ai/agent/security-review.md) as a deployment.
  If that denies it or is not available, nothing is staged.
- **No approval by accident:** an update never marks earlier, unreviewed changes as
  reviewed. Do not use `phoenix-review-trust-active` only to unblock updates.
- **Bound to this computer:** `phoenix.target` and the root file system must match.
- **Little authority:** the action can only stage the next boot. It accepts no command
  and no finished build, and cannot reboot or delete.
- The reviewer's own program is pinned separately in `agent/reviewer-claude.nix`.

It is not a malware scanner and no complete vulnerability check. Upgrading to a new
NixOS release stays a decision of its own.

## When it fails

- **Failed candidate:** its commit stays on its branch until the next run, with details in
  `failed-candidate.json`. The same candidate is retried after a day at the earliest.
- **Downloads stall:** Nix gives up after 30 idle seconds and tries three times. This is
  set for the Nix daemon in `modules/base`; options of a single build are ignored.
- **`source-capacity-exceeded`:** the repository is larger than the
  [shared limit](../../development/ai/agent/transport.json) of the deployment path.
- **The active source is refused because of its links:** see the
  [source contract](../../development/ai/agent/source-manifest.md).
- **A command failed although the system changed:** a service that did not start makes
  `switch` fail after activation. Look at the running system and the failed service
  before you repeat or roll back.

## For developers

Stock `system.autoUpgrade` has no separate preparation, no conditional holds and no
protected staging, so this module adds only those on top of systemd, Nix and Git.

- `runner.py` prepares, `candidate.py` applies holds and expiry; the
  [controller](../../development/ai/agent/README.md) decides.
- Publisher versions come from `nix flake prefetch`, which puts the source into the store;
  `nix flake metadata` may leave it only in Nix's Git cache.
- Error messages name the failed check and a category, never raw output or credentials.
- Checks use temporary Git repositories and never update or activate anything:
  `tests/run modules/services/updates`.
