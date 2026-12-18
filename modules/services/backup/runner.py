"""Run native Rustic operations against isolated, locally bound repositories."""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile
import time


def atomic_write(path, content, mode=0o600):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            os.fchmod(handle.fileno(), mode)
            handle.write(content.encode())
            handle.flush()
            os.fsync(handle.fileno())
            temp.replace(path)
            fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
            try:
                os.fsync(fd)
            finally:
                os.close(fd)
        finally:
            temp.unlink(missing_ok=True)


def canonical(path):
    if path.resolve(strict=False) != path:
        raise ValueError(f"symlink or noncanonical path: {path}")
    return path


def private(path, directory):
    info = path.lstat()
    kind = stat.S_ISDIR if directory else stat.S_ISREG
    if not kind(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o077:
        raise ValueError(f"expected protected root-owned {'directory' if directory else 'file'}: {path}")
    return path


def mount_table():
    def unescape(value):
        return re.sub(r"\\([0-7]{3})", lambda match: chr(int(match[1], 8)), value)

    result = {}
    for line in Path("/proc/self/mountinfo").read_text().splitlines():
        details, filesystem = line.split(" - ", 1)
        fields = details.split()
        kind, device, _ = filesystem.split(" ", 2)
        result[Path(unescape(fields[4]))] = (kind, unescape(device), fields[2])
    return result


def same_disk(left, right):
    # Btrfs subvolume mounts can have different st_dev values.
    if left[0] == "btrfs":
        return left[:2] == right[:2]
    return (left[0], left[2]) == (right[0], right[2])


def mounted_on(path, mounts):
    return next(mounts[parent] for parent in (path, *path.parents) if parent in mounts)


def grant_mirror_read(path, gid):
    # Set the root mode last so a partial migration is retried. Setgid
    # directories and Rustic's umask keep later encrypted files readable.
    for item in [*path.rglob("*"), path]:
        mode = item.lstat().st_mode
        if stat.S_ISDIR(mode):
            permissions = 0o2750
        elif stat.S_ISREG(mode):
            permissions = 0o640
        else:
            raise ValueError("unexpected entry in the protected Rustic repository")
        os.chown(item, -1, gid, follow_symlinks=False)
        item.chmod(permissions)


def mount_exclusion(path):
    # Literal exclusion in Rustic's override syntax.
    return "!" + re.sub(r"([*?\[\]{}\\])", r"\\\1", str(path))


def sources_for(group, state, mounts):
    sources = []
    mounted_children = set()
    for name in group["sources"] + group["optionalSources"]:
        source = canonical(Path(name))
        if source == Path("/") or source.is_relative_to(state) or state.is_relative_to(source):
            raise ValueError(f"backup state overlaps source: {source}")
        if name in group["optionalSources"] and not source.exists():
            print(f"Optional source absent: {source}", flush=True)
            continue
        if not (source.is_dir() or source.is_file()) or not same_disk(
            mounts[Path("/")], mounted_on(source, mounts)
        ):
            raise ValueError(f"expected a source file or directory on the primary filesystem: {source}")
        sources.append(str(source))
        mounted_children.update(path for path in mounts if path != source and path.is_relative_to(source))
    return sources, [mount_exclusion(path) for path in sorted(mounted_children)]


def anomalies(settings, previous_count, counts, growth, repository_bytes):
    added, deleted, modified = counts
    warnings = []
    for label, count in (("added", added), ("deleted", deleted), ("changed", modified),
                         ("affected in total", sum(counts))):
        ratio_hit = (count >= settings["changePercentMinCount"]
                     and count * 100 >= max(previous_count, 1) * settings["changePercent"])
        if count >= settings["changeCount"] or ratio_hit:
            warnings.append(f"{count:,} files {label} (previous snapshot had {previous_count:,})")
    relative_growth = (growth >= settings["growthPercentMinBytes"]
                       and growth * 100 >= max(repository_bytes, 1) * settings["growthPercent"])
    if growth >= settings["growthBytes"] or relative_growth:
        warnings.append(f"{growth / 2**20:,.1f} MiB in new packed data and metadata")
    return warnings


def diff_counts(output):
    match = re.search(r"^Files\s*:\s*\d+ =, (\d+) \+, (\d+) -, (\d+) M, (\d+) U$", output, re.M)
    if not match:
        raise ValueError("could not read Rustic's snapshot comparison summary")
    added, deleted, modified, metadata = map(int, match.groups())
    return added, deleted, modified + metadata


def snapshot_file_sizes(output):
    *rows, total = output.rstrip("\n").split("\n")
    summary = re.fullmatch(r"total: (\d+) dirs, (\d+) files, (\d+) bytes", total)
    if not summary:
        raise ValueError("could not read Rustic's snapshot listing totals")
    dirs = 0
    sizes = {}
    for row in rows:
        # Rustic 0.11 prints exact sizes and debug-quoted paths. Keep the
        # escaped key. Its raw symlink target can contain newline characters,
        # so verify the number of records and bytes against the native totals.
        node = re.fullmatch(
            r'([bcdlps-])[rwx?\-]{9}\s+(?:\?|\d+)\s+(?:\?|\d+)\s+(\d+)\s+'
            r'(?:\?|\d{1,2} [A-Za-z]{3} -?\d+ \d{2}:\d{2}) ("(?:[^"\\]|\\.)*") (.*)', row,
        )
        if not node:
            raise ValueError("could not read Rustic's snapshot file sizes")
        kind, size, path, target = node.groups()
        if kind == "d":
            dirs += 1
        if kind != "-":
            continue
        if target or path in sizes:
            raise ValueError("could not read Rustic's snapshot file sizes")
        sizes[path] = int(size)
    if (dirs, len(rows) - dirs, sum(sizes.values())) != tuple(map(int, summary.groups())):
        raise ValueError("Rustic's snapshot listing does not match its totals")
    return sizes


def files(count):
    return f"{count:,} file" + ("" if count == 1 else "s")


def examples(paths, count=3):
    def readable(path):
        try:
            decoded = json.loads(path)
        except ValueError:
            return path  # Keep Rustic's escaped form for non-JSON escapes.
        # Rustic lists snapshot paths relative to the filesystem root.
        return "/" + decoded.lstrip("/") if decoded.isprintable() else path

    shown = ", ".join(readable(path) for path in paths[:count])
    return f"e.g. {shown}" + (", …" if len(paths) > count else "")


class Repository:
    def __init__(self, config, name, group, warnings):
        self.config = config
        self.name = name
        self.group = group
        self.settings = group["settings"]
        self.warnings = warnings
        self.destination = Path(config["destination"])
        self.state = Path(config["state"])
        self.path = self.destination / name
        self.key = self.state / "keys" / name
        self.binding = self.state / "status" / f"{name}.binding"
        self.last = self.state / "status" / f"{name}.last"
        self.incomplete = self.state / "status" / f"{name}.incomplete"
        self.phone = config.get("phone") if name == "personal" else None
        self.mirror_state = self.state / "status" / "phone-mirror"

    def warn(self, message):
        message = f"{self.name}: {message}"
        self.warnings.append(message)
        print(f"WARNING: {message}", flush=True)

    def call(self, *args, path=None, strict_backup=False):
        result = subprocess.run(
            [self.config["rustic"], "--use-profile", self.config["profile"], "--no-progress", "--no-cache",
             "--repository", str(path or self.path), "--password-file", str(self.key), *args],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace", check=False,
            umask=0o027 if self.phone else 0o077,
        )
        if result.stderr:
            print(result.stderr, file=sys.stderr, end="", flush=True)
        if result.returncode:
            raise RuntimeError(f"Rustic {args[0]} exited with status {result.returncode}")
        if strict_backup and re.search(r"\[(ERROR|WARN)\]", result.stderr):
            raise RuntimeError("Rustic reported warnings while collecting the snapshot; see journal")
        return result.stdout

    def initialize(self):
        if self.path.exists() or self.binding.exists():
            raise ValueError("refusing initialization over an existing repository or binding")
        if not self.key.exists():
            atomic_write(self.key, secrets.token_urlsafe(48) + "\n")
        private(self.key, directory=False)
        # Publish only a complete native repository. Ignore any staging directory
        # left by an interrupted initialization and never reuse it as a repository.
        with tempfile.TemporaryDirectory(prefix=f".init-{self.name}-", dir=self.destination) as staging:
            new = Path(staging) / "repository"
            self.call("init", "--set-compression", str(self.settings["compression"]), path=new)
            new.rename(self.path)
            fd = os.open(self.destination, os.O_RDONLY | os.O_DIRECTORY)
            try:
                os.fsync(fd)
            finally:
                os.close(fd)

    def open(self, create):
        canonical(self.path)
        canonical(self.key)
        if not self.path.exists():
            if self.binding.exists():
                raise ValueError("bound repository is missing; restore it before retrying")
            if not create:
                return False
            self.initialize()
        if self.phone:
            info = self.path.lstat()
            if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid() or info.st_mode & 0o027:
                raise ValueError("mirrored repository must be owner-controlled with read-only group access")
        else:
            private(self.path, directory=True)
        private(self.key, directory=False)
        actual = json.loads(self.call("cat", "config"))
        expected = {"path": str(self.path), "id": actual["id"]}
        if self.binding.exists():
            private(self.binding, directory=False)
            if json.loads(self.binding.read_text()) != expected:
                raise ValueError("repository identity or path differs from its protected binding")
        elif create:
            atomic_write(self.binding, json.dumps(expected) + "\n")
        else:
            raise ValueError("maintenance requires an initialized repository binding")
        if self.phone and (info.st_gid, stat.S_IMODE(info.st_mode)) != (self.phone["gid"], 0o2750):
            grant_mirror_read(self.path, self.phone["gid"])
        return actual

    def check_free(self):
        free = shutil.disk_usage(self.destination).free
        if free < self.settings["minFreeBytes"]:
            self.warn(f"only {free / 2**30:.2f} GiB available on the backup filesystem")
            return False
        return True

    def allocated(self):
        output = subprocess.check_output(
            [self.config["du"], "-sx", "-B1", "--", self.path], text=True,
        )
        return int(output.split(maxsplit=1)[0])

    def snapshots(self):
        return json.loads(self.call("snapshots", "--json", "--group-by", ""))

    def verify_restore(self, snapshot_id):
        sample = canonical(Path(self.group["verificationDirectory"]))
        output = self.call("ls", "--json", "--recursive", f"{snapshot_id}:{sample}")
        for relative in json.loads(output):
            source = sample / relative
            if (not source.is_relative_to(sample) or source.resolve() != source
                    or not source.is_file() or source.stat().st_size > 16 * 1024 * 1024):
                continue
            with source.open("rb") as handle:
                baseline = hashlib.file_digest(handle, "sha256").digest()
            with tempfile.TemporaryDirectory(dir=self.state / "verification") as temp:
                target = Path(temp) / "restored"
                target.touch(mode=0o600)
                self.call("restore", "--no-ownership", f"{snapshot_id}:{source}", str(target))
                with target.open("rb") as handle:
                    if hashlib.file_digest(handle, "sha256").digest() == baseline:
                        print(f"{self.name}: native restore passed SHA-256 comparison", flush=True)
                        return
        raise RuntimeError(f"no stable representative file could be verified under {sample}")

    def backup(self, initial, mounts):
        policy = hashlib.sha256(json.dumps(self.group, sort_keys=True).encode()).hexdigest()
        last = json.loads(self.last.read_text()) if self.last.exists() else None
        if initial and last and last.get("policy") == policy and not self.incomplete.exists():
            return
        sources, mount_filters = sources_for(self.group, self.state, mounts)
        if not self.check_free():
            raise RuntimeError("free storage is below the configured backup floor")
        actual = self.open(create=True)
        before = self.allocated()
        previous = None
        if last and last.get("policy") == policy:
            previous_id = last["snapshot"]
            previous = next((snap for snap in self.snapshots() if snap["id"] == previous_id), None)
        atomic_write(self.incomplete, "Backup or first-run verification is in progress.\n")
        if actual["compression"] != self.settings["compression"]:
            self.call("config", "--set-compression", str(self.settings["compression"]))
        flags = ["--json", "--one-file-system", "--group-by", "",
                 "--exclude-if-present", "CACHEDIR.TAG"]
        if self.settings["gitIgnore"]:
            flags.append("--git-ignore")
        if self.group["ignoreFile"]:
            flags += ["--custom-ignorefile", self.group["ignoreFile"]]
        for pattern in [f"!{pattern}" for pattern in self.settings["excludes"]] + mount_filters:
            flags += ["--glob", pattern]
        snapshot = json.loads(self.call("backup", *flags, "--", *sources, strict_backup=True))
        snapshot_id = snapshot["id"]
        summary = snapshot["summary"]
        if not last:
            self.call("check", "--read-data")
            self.verify_restore(snapshot_id)
        if previous is not None:
            try:
                counts = diff_counts(self.call("diff", previous["id"], snapshot_id))
            except (ValueError, RuntimeError) as error:
                self.warn(f"snapshot comparison unavailable: {error}")
                counts = (0, 0, 0)
            for warning in anomalies(
                self.settings, previous["summary"]["total_files_processed"], counts,
                summary["data_added_packed"], before,
            ):
                self.warn(warning)
        after = self.allocated()
        self.check_free()
        report = {
            "group": self.name, "snapshot": snapshot_id, "sources": sources, "policy": policy,
            "logical_bytes": summary["total_bytes_processed"],
            "unique_file_bytes_added": summary["data_added_files"],
            "packed_file_bytes_added": summary["data_added_files_packed"],
            "packed_bytes_added": summary["data_added_packed"],
            "repository_allocated_bytes": after,
            "repository_allocated_delta_bytes": after - before,
            "free_bytes": shutil.disk_usage(self.destination).free,
            "seconds": summary["backup_duration"],
        }
        print("PHOENIX_BACKUP_REPORT " + json.dumps(report), flush=True)
        atomic_write(self.last, json.dumps(report) + "\n")
        self.incomplete.unlink()

    def maintain(self, full):
        if not self.open(create=False):
            print(f"{self.name}: repository not yet initialized", flush=True)
            return
        if full:
            self.call("check", "--read-data")
            print(f"{self.name}: full-data integrity verification passed", flush=True)
            return
        self.call("check")
        if self.incomplete.exists() or not self.last.exists():
            self.warn("retention deferred until a successful backup and verification")
            return
        retention = ["--keep-daily", str(self.settings["keepDaily"]),
                     "--keep-weekly", str(self.settings["keepWeekly"])]
        if self.phone:
            mirror = self.read_mirror_state()
            latest = json.loads(self.last.read_text())["snapshot"]
            if mirror is None or latest != mirror["baseline"]:
                self.warn("personal retention deferred pending a clean mirror comparison")
                return
            # Syncthing can apply prune deletions before the replacement indexes.
            # Forget only snapshot records and keep one complete restore anchor,
            # plus each unexpired snapshot from before files became empty.
            now = time.time()
            keep = {snapshot: until for snapshot, until in mirror.get("keep", {}).items() if until > now}
            for snapshot in [mirror["anchor"], *keep]:
                retention += ["--keep-id", snapshot]
            self.call("forget", "--group-by", "", *retention)
            if keep != mirror.get("keep", {}):
                mirror["keep"] = keep
                atomic_write(self.mirror_state, json.dumps(mirror) + "\n")
        else:
            if not self.check_free():
                self.warn("retention deferred because Rustic may need space to repack")
                return
            self.call("forget", "--prune", "--group-by", "", *retention)
        self.call("check")
        print(f"{self.name}: retention and integrity verification passed", flush=True)

    def read_mirror_state(self):
        if not self.mirror_state.exists():
            return None
        private(self.mirror_state, directory=False)
        mirror = json.loads(self.mirror_state.read_text())
        snapshot_id = re.compile(r"[a-f0-9]{64}")
        keep = mirror.get("keep", {})
        if (not {"anchor", "baseline"} <= set(mirror) <= {"anchor", "baseline", "keep"}
                or not isinstance(keep, dict)
                or any(type(until) is not int for until in keep.values())
                or any(not isinstance(value, str) or not snapshot_id.fullmatch(value)
                       for value in (mirror["anchor"], mirror["baseline"], *keep))):
            raise ValueError("invalid phone mirror state")
        return mirror

    def phone_emptied(self, candidate, baseline):
        """Describe previously nonempty files that became empty, a corruption sign."""
        before, after = (
            snapshot_file_sizes(self.call(
                "ls", "--long", "--numeric-uid-gid", "--recursive", "--summary", snapshot_id,
            ))
            for snapshot_id in (baseline, candidate)
        )
        if not before:
            raise ValueError("phone comparison snapshot has no regular files")
        # Deletions and moves are routine; retention keeps them restorable.
        emptied = sorted(path for path, size in before.items() if size > 0 and after.get(path) == 0)
        return f"{files(len(emptied))} became empty ({examples(emptied)})" if emptied else None

    def check_phone_mirror(self):
        latest = json.loads(self.last.read_text())["snapshot"]
        mirror = self.read_mirror_state()
        if mirror is None:
            self.call("check", "--read-data")
            mirror = {"anchor": latest, "baseline": latest}
            atomic_write(self.mirror_state, json.dumps(mirror) + "\n")
            print(f"Phone mirror restore anchor: {latest}", flush=True)
        elif latest != mirror["baseline"]:
            # Compare each snapshot with the previous one exactly once, so a
            # finding produces one notice and never blocks retention. The
            # pre-change snapshot is pinned for the normal retention horizon.
            finding = self.phone_emptied(latest, mirror["baseline"])
            if finding:
                days = self.settings["keepDaily"] + 7 * self.settings["keepWeekly"]
                until = int(time.time()) + days * 86400
                mirror.setdefault("keep", {})[mirror["baseline"]] = until
                self.warn(f"{finding}. No action needed if intended: the earlier "
                          f"version stays restorable from snapshot {mirror['baseline'][:8]} until "
                          f"{time.strftime('%d %b %Y', time.localtime(until))}")
            mirror["baseline"] = latest
            atomic_write(self.mirror_state, json.dumps(mirror) + "\n")
        allocated = self.allocated()
        if allocated >= self.phone["warnBytes"]:
            self.warn(f"phone mirror uses {allocated / 2**30:.2f} GiB on Phoenix; check phone storage")


JOB_ERRORS = (OSError, ValueError, RuntimeError, subprocess.SubprocessError)


def run_attempt(config, action, pending, warnings, final):
    state = private(canonical(Path(config["state"])), directory=True)
    with (state / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        mounts = mount_table()
        destination = canonical(Path(config["destination"]))
        if (destination == state or not destination.is_relative_to(state)
                or not same_disk(mounts[Path("/")], mounted_on(destination, mounts))):
            raise ValueError("backup destination must be inside protected state on the primary filesystem")
        parents = [path for path in reversed(destination.parents) if path.is_relative_to(state) and path != state]
        for path in [state / "keys", state / "status", state / "verification", *parents, destination]:
            canonical(path).mkdir(mode=0o700, exist_ok=True)
            private(path, directory=True)

        failed = []
        for name in pending:
            current_warnings = []
            try:
                repo = Repository(config, name, config["groups"][name], current_warnings)
                if action in ("initial", "daily"):
                    repo.backup(action == "initial", mounts)
                    if repo.phone:
                        # Initial runs can skip snapshot creation on upgraded hosts.
                        # Open to migrate repository permissions before the bind mount.
                        if action == "initial":
                            repo.open(create=False)
                            repo.check_phone_mirror()
                        else:
                            try:
                                repo.check_phone_mirror()
                            except JOB_ERRORS as error:
                                repo.warn(f"phone mirror safety comparison unavailable: {error}")
                else:
                    repo.maintain(action == "full")
            except JOB_ERRORS as error:
                print(f"ERROR: {name} {action}: {error}", file=sys.stderr, flush=True)
                failed.append(name)
                if final:
                    warnings.extend(current_warnings)
            else:
                warnings.extend(current_warnings)
        return failed


def main(config, action):
    pending = list(config["groups"])
    warnings = []
    delays = [0, *config.get("retryDelays", [])]
    for index, delay in enumerate(delays):
        if delay:
            print(f"{action}: retrying unfinished backup work in {delay} seconds", flush=True)
            time.sleep(delay)
        try:
            pending = run_attempt(config, action, pending, warnings, final=index == len(delays) - 1)
        except JOB_ERRORS as error:
            print(f"ERROR: {action} setup: {error}", file=sys.stderr, flush=True)
        if not pending:
            break
    if warnings:
        atomic_write(Path(config["notices"]) / "warnings", "\n".join(dict.fromkeys(warnings)) + "\n", 0o644)
    return int(bool(pending))


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[2] not in ("initial", "daily", "weekly", "full"):
        raise SystemExit("usage: runner.py CONFIG initial|daily|weekly|full")
    raise SystemExit(main(json.loads(Path(sys.argv[1]).read_text()), sys.argv[2]))
