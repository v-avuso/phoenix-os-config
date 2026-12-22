# Body of git filter-repo's commit callback, used by phoenix-push.
# A module file has an ordered list of places: the current folder, then the
# former paths, newest move first. In every commit the first place that exists
# supplies the file, so the exported tree depends on that commit alone, and a
# later move only prepends a place that no earlier commit has.
import os, subprocess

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


commit.file_changes = [supply(name) for name in
                       sorted({module_name(c.filename) for c in commit.file_changes} - {None})]
