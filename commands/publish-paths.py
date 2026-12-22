# Body of git filter-repo's commit callback, used by phoenix-push.
# Maps each changed file to its place in the module. A former path counts only
# while the module folder does not hold that file itself, so a path that lives
# on for something else after the move neither collides nor leaks in.
import os, subprocess

folder, *former = os.environb[b"PHOENIX_PUBLISH_PATHS"].split(b"\n")
former = [line.split(b"==>") for line in former if line]


def in_folder(name):
    return subprocess.run(
        [b"git", b"cat-file", b"-e", commit.original_id + b":" + folder + b"/" + name],
        stderr=subprocess.DEVNULL).returncode == 0


current, earlier = {}, {}
for change in commit.file_changes:
    name = change.filename
    if name.startswith(folder + b"/"):
        change.filename = name[len(folder) + 1:]
        current[change.filename] = change
        continue
    for old, new in former:
        if name == old or (old.endswith(b"/") and name.startswith(old)):
            change.filename = new + name[len(old):]
            if not in_folder(change.filename):
                earlier[change.filename] = change
            break
commit.file_changes = [value for _, value in sorted({**earlier, **current}.items())]
