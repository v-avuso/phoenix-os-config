"""Select which system generations survive cleanup and appear in the boot menu.

One rule for the weekly timer, `phoenix-gc` and the Lanzaboote install hook.
"""
import argparse
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import NamedTuple

KEEP_DAYS = 14
KEEP_NEWEST = 10
KEEP_BOOTED = 5

PROFILE = Path("/nix/var/nix/profiles/system")
BOOTED = Path("/run/booted-system")
RECORD = Path("/var/lib/phoenix-generations/booted")


class Generation(NamedTuple):
    number: int
    created: float
    system: str


def read_generations(profile):
    pattern = re.compile(re.escape(profile.name) + r"-(\d+)-link")
    found = []
    for link in profile.parent.iterdir():
        if match := pattern.fullmatch(link.name):
            found.append(Generation(int(match[1]), link.lstat().st_mtime, os.path.realpath(link)))
    return sorted(found)


def read_record(record):
    try:
        return record.read_text().split()
    except FileNotFoundError:
        return []


def record_boot(record, system):
    """Move `system` to the end of the known-booted list and trim the list."""
    systems = [entry for entry in read_record(record) if entry != system] + [system]
    temporary = record.with_name(record.name + ".new")
    temporary.write_text("\n".join(systems[-KEEP_BOOTED:]) + "\n")
    temporary.replace(record)


def pinned(generations, systems):
    """Newest generation number of each system that must never be dropped."""
    newest = {generation.system: generation.number for generation in generations}
    return {newest[system] for system in systems if system in newest}


def select_keep(generations, pins, now):
    cutoff = now - KEEP_DAYS * 86400
    return pins | {g.number for g in generations[-KEEP_NEWEST:]} | {
        g.number for g in generations if g.created >= cutoff
    }


def select_menu(generations, pins, limit):
    """Pinned generations first, then the newest ones, at most `limit` in total."""
    others = [g.number for g in generations if g.number not in pins]
    room = max(limit - len(pins), 1)
    return pins | set(others[-room:])


def orphaned_entries(esp):
    """NixOS text entries of the former boot loader whose kernel file is gone."""
    found = []
    for entry in sorted(esp.glob("loader/entries/nixos-*.conf")):
        if not entry.is_file():
            continue
        kernel = re.search(r"^linux\s+/*(\S+)", entry.read_text(), re.MULTILINE)
        if not kernel:
            continue
        try:
            # Unlike Path.exists(), any other error stops the cleanup.
            os.stat(esp / kernel[1])
        except FileNotFoundError:
            found.append(entry)
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("record-boot", help="remember the booted system as working")
    prune = commands.add_parser("prune", help="delete generations outside the rule")
    prune.add_argument("--dry-run", action="store_true")
    clean = commands.add_parser("clean-entries", help="delete boot entries without a kernel")
    clean.add_argument("--dry-run", action="store_true")
    clean.add_argument("esp", type=Path)
    menu = commands.add_parser("menu", help="print the generation links for the boot menu")
    menu.add_argument("--limit", type=int, required=True)
    arguments = parser.parse_args()

    if arguments.command == "record-boot":
        record_boot(RECORD, os.path.realpath(BOOTED))
        return

    if arguments.command == "clean-entries":
        orphans = orphaned_entries(arguments.esp)
        names = " ".join(entry.stem for entry in orphans) or "none"
        print(f"Deleting {len(orphans)} boot entries without a kernel: {names}", flush=True)
        for entry in orphans:
            if not arguments.dry_run:
                entry.unlink()
        return

    generations = read_generations(PROFILE)
    if not generations:
        sys.exit(f"no generations found for {PROFILE}")
    systems = [os.path.realpath(BOOTED), os.path.realpath(PROFILE), *read_record(RECORD)]
    pins = pinned(generations, systems)

    if arguments.command == "menu":
        for number in sorted(select_menu(generations, pins, arguments.limit)):
            print(PROFILE.with_name(f"{PROFILE.name}-{number}-link"))
        return

    keep = select_keep(generations, pins, time.time())
    drop = [str(g.number) for g in generations if g.number not in keep]
    print(f"Keeping {len(keep)} generations (always kept: {sorted(pins)})")
    print(f"Deleting {len(drop)} generations: {' '.join(drop) or 'none'}", flush=True)
    if drop and not arguments.dry_run:
        subprocess.run(["nix-env", "-p", PROFILE, "--delete-generations", *drop], check=True)


if __name__ == "__main__":
    main()
