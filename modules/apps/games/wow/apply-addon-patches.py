"""Publish explicitly configured addon patches before the managed game launch."""
import ctypes
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def exchange(source, replacement):
    rename = ctypes.CDLL(None, use_errno=True).renameat2
    rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(-100, os.fsencode(source), -100, os.fsencode(replacement), 2):
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error))


def inventory(root):
    entries = [root, *root.rglob("*")]
    return {
        path.relative_to(root): (stat.st_ino, stat.st_mtime_ns, stat.st_size)
        for path in entries
        for stat in (path.lstat(),)
    }


def apply(root, folder, command, running):
    if Path(folder).name != folder or folder in ("", ".", ".."):
        raise ValueError("invalid addon folder")
    live = root / folder
    if live.is_symlink():
        raise ValueError("addon folder is a symbolic link")
    if not live.is_dir():
        return
    original = inventory(live)
    with tempfile.TemporaryDirectory(prefix=".phoenix-addon-patch-", dir=root.parent) as work:
        staged = Path(work) / folder
        result = subprocess.run([*command, str(live), str(staged)], capture_output=True,
                                text=True, timeout=15, check=False)
        if result.returncode:
            raise ValueError(result.stderr.strip()[:500] or f"patch exited with {result.returncode}")
        if not staged.exists():
            return  # Adapter verified that the patch is already installed.
        if staged.is_symlink() or not staged.is_dir():
            raise ValueError("adapter did not produce an addon directory")
        if subprocess.run([running], check=False).returncode != 1:
            raise ValueError("WoW is running or its process state is unavailable")
        if inventory(live) != original:
            raise ValueError("the add-on manager changed files during staging")
        exchange(live, staged)


def main(root, manifest, running):
    if not root.is_dir():
        return
    if subprocess.run([running], check=False).returncode != 1:
        return
    for folder, command in json.loads(manifest.read_text()).items():
        try:
            apply(root, folder, command, running)
        except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
            message = f"{folder}: {exc}"
            print(message, file=sys.stderr)
            subprocess.run(["notify-send", "--app-name=Phoenix WoW",
                            "Add-on patch skipped", message], check=False)


if __name__ == "__main__":
    root, manifest, running = sys.argv[1:]
    main(Path(root), Path(manifest), running)
