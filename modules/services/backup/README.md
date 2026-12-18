# Phoenix Rustic backups

## Intentions

Keep versioned, recoverable copies of selected local data with a small operational
surface. Each named group has its own encrypted Rustic repository. The protected
repository directory defaults to `/var/lib/phoenix-backup/repositories` on the
primary filesystem. This protects against ordinary user processes and accidental
edits or deletion. The local originals and repositories share that drive. The
phone mirror and offline copies provide separate recovery locations.

## Coverage and operation

The [4 TB metal configuration](../../../hosts/metal/ssd4tb/backup.nix) defines
these groups:

| Group | Sources | Main exclusions and limits |
| --- | --- | --- |
| `personal` | `~/Documents`, `~/sync/knowledge`, `~/sync/scans`, `~/sync/personal`, and `~/backups/old-personal-backups` when present | Sync bookkeeping, temporary files, Obsidian caches and the old location of the migrated backup directory |
| `code` | `~/repos/code` plus the two nominated Phoenix linked worktrees under `~/.codex/worktrees` and `/tmp` when present | Project ignore rules with reviewed inclusion exceptions, plus explicit package cache, generated output and test report exclusions |
| `firefox-session` | Hardened Firefox profile's `~/.mozilla/firefox/hardened/sessionstore-backups` and `sessionstore.jsonlz4` when present | Saved open windows and tabs. Bookmarks, the live browser databases and the rest of the profile are outside this group. |

Casual downloads, desktop files, large photo and media collections, game and
application profiles, and existing backups are deferred pending source review.
All groups skip named cache directories marked with `CACHEDIR.TAG` and nested
mounts. Source directories must be on the primary filesystem. Updates configure
`services.phoenixBackup.groups` and optional per-group `overrides`. The
`gitIgnore` override enables Rustic's native filtering, and `inclusionRules` uses
Git-ignore syntax, with `!` to include a file. Re-include an ignored parent
directory before its children, and check the paths in a trial snapshot after
changing filters. A command-line include glob turns on allowlist filtering, so
use the inclusion rules for Git-ignore exceptions. Use absolute paths for
path-specific exclusions. The dedicated backup state path is forbidden as a source.

The code group enables `gitIgnore`. Its inclusion rules preserve the reviewed
ignored drafts and settings in `.codex`, `.obsidian` and `.vscode`, the embedded
Git metadata in `.local`, project files under `data`, `backups` and `tests`,
and the workbook `reference.xlsx`. The host configuration lists the
overrides. Add an exception when valuable new work matches a project ignore rule.

Phoenix's personal Syncthing share ignores the top-level `/_backups` directory.
Before moving its local contents, apply and verify the ignore rule and complete
a scan with the source in place. The archive's new local path is
`~/backups/old-personal-backups`, included in the personal backup whenever
present. The ignore applies on Phoenix and lets existing copies stay on peers.

The daily backup runs at 05:00 Europe/Berlin. Weekly maintenance runs at 03:15
on Sundays and full checks at 04:15 on the first of each month, in the host's
local time. Persistent timers catch up when the machine next runs. Failed work
retries after 1, 5, and 15 minutes. Completed repositories are skipped on retry,
and the service releases the shared lock during each wait. The failure notification
is sent if the job exhausts its retries. An initial run checks all packed data
and restores a representative file from each new repository for SHA-256
comparison. Weekly maintenance checks, applies the union of 28 daily and eight
weekly retention buckets and checks again. Code and Firefox also prune unused
packs. Monthly verification reads all packed data. One lock serializes the
system jobs. Repository identity bindings prevent maintenance against a different
repository at the expected path.
The default Zstandard compression level is 3.

```sh
systemctl list-timers 'phoenix-backup-*'
journalctl -u phoenix-backup-initial -u phoenix-backup-daily \
  -u phoenix-backup-weekly -u phoenix-backup-full
```

Failures and warnings go to the journal and the Phoenix desktop notification
service when a desktop session is available. The configured free-space floor
pauses writes, including prune operations that need working space. After the
first successful snapshot the runner compares Rustic file changes and the size
of packed additions against the previous snapshot and repository size. Anomaly
warnings leave snapshots in place. The journal's `PHOENIX_BACKUP_REPORT` records
included logical bytes, distinct file bytes added, packed bytes, allocated
repository bytes, free space and backup duration.

## Browse and restore

Run these commands from the operator's terminal. Replace `personal` with
`code` or `firefox-session` as needed.

```sh
sudo -H rustic -P phoenix-backup-personal snapshots
```

Use a private parent directory for a read-only Thunar mount. Rustic exposes
the FUSE mount to other users under normal filesystem permissions, and the
private parent keeps traversal limited to the operator. Run this in one terminal
and open the printed path in Thunar. Close Thunar and stop Rustic with Ctrl+C
after browsing. If needed, use `sudo umount` on the printed mount point, then
remove the empty temporary directories. Avoid leaving the mount open during
weekly maintenance.

```sh
browse=$(mktemp -d)
mkdir "$browse/snapshots"
printf '%s\n' "$browse/snapshots"
sudo -H rustic -P phoenix-backup-personal mount --option ro --option noexec "$browse/snapshots"
```

Use a listed snapshot ID and a path from that snapshot. These commands create two
fresh restore destinations. Inspect the results there before copying any file
back into use.

```sh
snapshot='REPLACE_WITH_SNAPSHOT_ID'
sudo -H rustic -P phoenix-backup-personal ls --recursive "$snapshot"

single=$(mktemp -d)
touch "$single/recovered"
sudo -H rustic -P phoenix-backup-personal restore \
  "$snapshot:$HOME/Documents/REPLACE_WITH_FILE" "$single/recovered"

whole=$(mktemp -d)
sudo -H rustic -P phoenix-backup-personal restore "$snapshot" "$whole"
```

The code repository preserves Git objects, branches, indexes, worktree files and
their shared metadata together for the selected paths. A linked checkout restored
alone can still point at an absent Git directory. Restore its common repository
too. For a relocated restore, treat `.git` pointers as references to the original
system until repaired. From the restored primary checkout, run
`git worktree repair /absolute/path/to/restored/linked-worktree` for every
relocated worktree and verify that `git rev-parse --git-common-dir` on each
resolves inside the restored repository before running normal Git commands.
Reconcile stale or broken links in the restored copy before using it. Backups
read live files, so quiesce repository writes when making a recovery snapshot
that must capture a consistent in-progress operation.

### Firefox session recovery

Restore a `firefox-session` snapshot to a fresh directory as above. Pick a
restored `sessionstore.jsonlz4`, `recovery.jsonlz4`, or `previous.jsonlz4` from
the desired session. Session files can contain private URLs and form state.
Keep the staging directory and the recovered file private.

Quit Firefox completely. Save the existing hardened profile's
`sessionstore.jsonlz4` and `sessionstore-backups` to a separate private
directory before replacing anything. As the profile owner, copy the chosen
restored file into the profile root as `sessionstore.jsonlz4` and give it mode
0600. Start Firefox and use **History → Restore Previous Session** if the
session does not reopen automatically. [Mozilla session recovery instructions](https://support.mozilla.org/en-US/questions/1395450)

## Daily phone mirror

Syncthing's **Phoenix personal recovery** share exposes the encrypted personal
repository at `~/sync/backup/repository`. The read-only bind mount points at the
directory Rustic already writes to. Every daily backup adds a dated snapshot
in the same repository. New and changed repository files sync to **Receive
Only** on the phone as they become available. An interrupted transfer can
already show a new snapshot ID before all of its packs have arrived.

The initial checked snapshot is pinned as a restore anchor. Weekly personal
retention removes expired snapshot records and preserves that anchor. Physical
prune can replace indexes or relocate data even with repacking disabled, and
Syncthing may apply those deletions before the replacement files. Automatic
pack and index pruning is therefore disabled for the mirrored personal
repository. Code and Firefox keep their normal pruning. The mirror can grow
even when older snapshots expire, and Phoenix warns above the configured
`phone.warnBytes` size (4 GiB with the current configuration). The warning
prompts a storage review. Growth depends on the new chunks created by source
changes, so low turnover can keep it slow. Initial phone sync and off-device
copies require space for the complete repository.

The daily personal check compares each new snapshot with the previous one
once. Previously nonempty files becoming empty can signal corruption or
encryption, so it sends one informational notice with example paths. Moves
and deletions are routine and stay silent: snapshot retention already keeps
them restorable for about three months. The notice needs no action:
retention keeps running and pins the pre-change snapshot for the normal
retention horizon (`keepDaily` days plus `keepWeekly` weeks). The original
`personal.tar` stays in the share as a legacy recovery copy. Its separate
`phone-export` password only opens that archive.

For recovery on a replacement computer, bring the phone's `repository`
directory into a private location and use the offline **personal** password.
Pause syncing or work from a stable copy during recovery. Use an explicit older
snapshot ID if a sync was interrupted, since the latest ID may be incomplete.
Use a fresh destination before copying restored files into use:

```sh
repo=/private/phone-copy/repository
key=/private/recovery-keys/personal
rustic --repository "$repo" --password-file "$key" snapshots
rustic --repository "$repo" --password-file "$key" check --read-data
dest=$(mktemp -d)
rustic --repository "$repo" --password-file "$key" restore --no-ownership SNAPSHOT_ID "$dest"
```

If only an older snapshot was fully transferred and ordinary restore cannot
read its index, retry the explicit older ID with Rustic's `--check-index`.
The [isolated check](tests/check.nix) exercises both transfer and recovery:

```sh
nix build --no-link .#checks.x86_64-linux.phone-backup
python3 -B modules/services/backup/tests/runner.py "$(command -v rustic)"
```

The check uses disposable Rustic data and two loopback Syncthing peers. It
asserts daily incremental sync, older restores during a partial transfer,
recovery after resume, metadata retention and convergence after physical prune
on the fixture. The check has no physical-phone or live-storage side effects.
The standalone runner fixture uses temporary data to check permission
migration, growth and loss warnings, retention holds, and retry behavior.

### Deferred cleanup and phone reseeding

Leave physical pruning disabled on the mirrored personal repository until space
warrants a reviewed cleanup. Syncthing can report a complete phone copy before
pruning starts and still apply deletions ahead of replacements during the next
transfer. A pause around the prune and per-file Syncthing versions do not make
that transfer a repository transaction. The disposable test verifies recovery
after a prune converges. Continuous recovery throughout an in-place prune
transfer still needs a verified procedure.

When cleanup is warranted, first verify an independent offline repository copy.
Review the retained snapshot IDs, including the mirror's restore anchor. If
choosing a full phone reseed, plan to protect the old phone copy from repository
deletions during maintenance, then sync the pruned Phoenix repository into an
empty receiver directory. This copies the existing repository. Running
`rustic init` would create a new repository and would leave the retained
history behind. Keep the offline copy until the new phone copy has fully synced
and a sample restores from it. Physical prune and reseed of the phone mirror
remain manual.

### Offline USB copy

Copy the whole repository into a fresh dated directory on an encrypted USB drive.
Rustic already compresses the data before encryption, so ZIP usually saves
little space. Copy under the backup service's shared lock to get a consistent
repository and exclude service-managed writes during the copy. Avoid manual
Rustic writes during the copy as well. This example uses the default personal
repository.

```sh
(
  usb=/absolute/path/to/the/mounted/usb
  mountpoint -q -- "$usb" || exit 1
  copy=$(mktemp -d -- "$usb/phoenix-$(date +%F).XXXXXX") || exit 1
  sudo flock --exclusive /var/lib/phoenix-backup/lock \
    cp -R -- /var/lib/phoenix-backup/repositories/personal "$copy/personal" || exit 1
  printf 'Repository copy: %s\n' "$copy/personal"
  sudo -H rustic --no-cache --repository "$copy/personal" \
    --password-file /var/lib/phoenix-backup/keys/personal check --read-data
)
```

Restore a sample from the USB repository into a fresh directory, following the
restore example above with the copied repository path. Keep a recoverable
offline password copy outside the repository. Unmount and disconnect the USB
drive after the copy and checks complete.

## Credential recovery

On first use the service creates a random password per group in the root-owned
`/var/lib/phoenix-backup/keys` directory. Passwords never enter the Nix store.
The corresponding `/var/lib/phoenix-backup/status/*.binding` records the
protected repository ID and path. Access to these files requires operator
privilege. The repositories' own `keys/` entries contain encrypted Rustic key
material and depend on knowing a valid password.

Keep an encrypted offline copy of the password files, including `personal` and any legacy `phone-export`,
and bindings on operator-controlled media separate from this drive. After
unlocking and mounting that
media, set `recovery_archive` to an absolute pathname in its private directory,
then run the following from the operator's terminal. The archive contains
secrets, so keep it on encrypted media and use a new filename.

```sh
sudo sh -c 'umask 077; cd /var/lib/phoenix-backup &&
  tar -cf "$1" keys status/*.binding' sh "$recovery_archive"
```

Recover the matching repository data independently of this archive. On the
original layout, restore the matching passwords and bindings with root ownership,
mode 0700 on the private directories and 0600 on the files before scheduled
maintenance resumes. On a recovery machine, open a copied repository directly
with `rustic --repository /recovery/repo --password-file /private/group snapshots`
and check that the expected snapshots are readable. Review a path or repository
identity change before allowing the scheduled writer to operate.

Secondary-drive replication, continuous malware watchers and Btrfs or system
recovery are follow-up work.
