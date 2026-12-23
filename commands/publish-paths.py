# Body of git filter-repo's commit callback, used by phoenix-push.
# A module file has an ordered list of places: the current folder, then the
# former paths, newest move first. In every commit the first place that exists
# supplies the file, so the exported tree depends on that commit and its past
# alone, and a later move only prepends a place that no earlier commit has.
# Messages stay as written, plus a pointer to the signed original.
import os, re, subprocess

places = os.environb[b"PHOENIX_PUBLISH_PATHS"].split(b"\n")
places = [(places[0] + b"/", b"")] + [tuple(p.split(b"==>")) for p in places[1:] if p]


def git(*args):
    return subprocess.run([b"git", *args], check=True, capture_output=True).stdout


def names_in(path, among):
    for old, new in among:
        if path == old or (old.endswith(b"/") and path.startswith(old)):
            return new + path[len(old):]


def in_use():
    """Former places end with the move: what appears there later is something else."""
    alive = []
    for old, new in places:
        newer = [o + new[len(n):] for o, n in alive if new.startswith(n) and (o.endswith(b"/") or n == new)]
        if not any(git(b"rev-list", b"-1", commit.original_id, b"--", path.rstrip(b"/")) for path in newer):
            alive.append((old, new))
    return alive


def supply(name, alive):
    for old, new in alive:
        path = old + name[len(new):]
        if (name == new or old.endswith(b"/") and name.startswith(new)) and names_in(path, alive) == name:
            entry = git(b"ls-tree", commit.original_id, b"--", path).split()
            if entry and entry[1] == b"blob":
                return FileChange(b"M", name, entry[2], entry[0])
    return FileChange(b"D", name)


names = sorted({names_in(c.filename, places) for c in commit.file_changes} - {None})
alive = in_use() if names else places
changed = [names_in(c.filename, alive) for c in commit.file_changes]
commit.file_changes = [supply(name, alive) for name in names]
# A commit can touch the module only on the side. Its message then talks about
# things a reader of the module repository cannot see, so say that. Everything here
# depends on the commit and its past alone, which keeps published hashes stable.
body = commit.message.rstrip(b"\n")
last = body.split(b"\n\n")[-1].split(b"\n")
trailers = b"\n\n" in body and all(re.match(rb"[A-Z][a-z]+(-[A-Za-z]+)+: ", line) for line in last)
start = commit.original_id == os.environb[b"PHOENIX_PUBLISH_START"]
if start or None in changed:
    note = (b"Earlier history is not part of this repository." if start else
            b"This commit also changed other parts of Phoenix, which are not shown here.")
    head, tail = (body.rsplit(b"\n\n", 1) if trailers else (body, b""))
    body = head + b"\n\n" + note + (b"\n\n" + tail if trailers else b"")
origin = b"Phoenix-commit: " + os.environb[b"PHOENIX_PUBLISH_SOURCE"] + b"@" + commit.original_id
commit.message = body + (b"\n" if trailers else b"\n\n") + origin + b"\n"
