# Body of git filter-repo's commit callback, used by phoenix-push.
# A module file has an ordered list of places: the current folder, then the
# former paths, newest move first. In every commit the first place that exists
# supplies the file, so the exported tree depends on that commit alone, and a
# later move only prepends a place that no earlier commit has.
# Messages stay as written, plus a pointer to the signed original.
import os, re, subprocess

places = os.environb[b"PHOENIX_PUBLISH_PATHS"].split(b"\n")
places = [(places[0] + b"/", b"")] + [tuple(p.split(b"==>")) for p in places[1:] if p]


def module_name(path):
    for old, new in places:
        if path == old or (old.endswith(b"/") and path.startswith(old)):
            return new + path[len(old):]


def supply(name):
    for old, new in places:
        path = old + name[len(new):]
        if (name == new or old.endswith(b"/") and name.startswith(new)) and module_name(path) == name:
            entry = subprocess.run([b"git", b"ls-tree", commit.original_id, b"--", path],
                                   check=True, capture_output=True).stdout.split()
            if entry and entry[1] == b"blob":
                return FileChange(b"M", name, entry[2], entry[0])
    return FileChange(b"D", name)


changed = [module_name(c.filename) for c in commit.file_changes]
names = sorted(set(changed) - {None})
commit.file_changes = [supply(name) for name in names]

# A commit can touch the module only on the side. Its message then talks about
# things a reader of the module repository cannot see, so say that. Everything here
# depends on the commit alone, which keeps published hashes stable.
elsewhere = changed.count(None)
if elsewhere > len(names):
    commit.message = b"phoenix: " + commit.message
body = commit.message.rstrip(b"\n")
last = body.split(b"\n\n")[-1].split(b"\n")
trailers = b"\n\n" in body and all(re.match(rb"[A-Z][a-z]+(-[A-Za-z]+)+: ", line) for line in last)
if elsewhere:
    note = b"This commit also changed other parts of Phoenix, which are not shown here."
    head, tail = (body.rsplit(b"\n\n", 1) if trailers else (body, b""))
    body = head + b"\n\n" + note + (b"\n\n" + tail if trailers else b"")
origin = b"Phoenix-commit: " + os.environb[b"PHOENIX_PUBLISH_SOURCE"] + b"@" + commit.original_id
commit.message = body + (b"\n" if trailers else b"\n\n") + origin + b"\n"
