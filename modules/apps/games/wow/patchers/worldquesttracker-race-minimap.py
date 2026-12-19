"""Stage WorldQuestTracker with its race minimap reacting only to race quests.

WorldQuestTracker v12.1.7.562 `racing_helper.lua` listens to
QUEST_WATCH_LIST_CHANGED and treats every quest added to tracking as a race
start. Tracking an ordinary quest during or after a race replaces the current
race ID with one that has no track data, so the still-running minimap OnUpdate
indexes nil every frame and the race end never stops it until a reload.
The patch accepts a start only for quests with race data (directly or through
WQT_UseSameTrack); other quests fall through to the unchanged end branch, which
ignores them. Once upstream adds such a check, this adapter does nothing.

The anchor is a code fragment searched anywhere in the file, never a line
number. It must match exactly once, first verbatim, then ignoring indentation
and line wrapping. A missing or ambiguous anchor fails closed."""
import argparse
import re
from pathlib import Path
import shutil

HELPER = "racing_helper.lua"
MARKER = "-- Phoenix: race quests only"
UPSTREAM_FIX = "bIsStartingRace and (WQT_RaceData[questId]"
# One-line anchor and replacement keep the file's own line endings intact.
ANCHOR = "if (bIsStartingRace) then"
REPLACEMENT = ("if (bIsStartingRace and (WQT_RaceData[questId] or WQT_UseSameTrack[questId])) then "
               + MARKER)


class AnchorError(ValueError):
    """The expected WorldQuestTracker source landmark is missing or ambiguous."""


def loose_pattern(anchor):
    """Match anchor tokens exactly while tolerating reindentation and line wrapping."""
    return re.compile(r"\s+".join(re.escape(token) for token in anchor.split()))


def replace_once(source, old, new):
    count = source.count(old)
    if count == 1:
        return source.replace(old, new, 1)
    if count == 0:
        matches = list(loose_pattern(old).finditer(source))
        if len(matches) == 1:
            start, end = matches[0].span()
            return source[:start] + new + source[end:]
        count = len(matches)
    raise AnchorError(f"expected 1 anchor {old!r}, found {count}")


def version(source):
    for toc in sorted(source.glob("*.toc")):
        for line in toc.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("## Version:"):
                return line.split(":", 1)[1].strip()
    return "(unknown version)"


def stage(source, destination):
    if destination == source or source in destination.parents:
        raise ValueError("Use a separate destination outside the source add-on")
    text = (source / HELPER).read_bytes().decode("utf-8")
    if MARKER in text or UPSTREAM_FIX in text:
        return  # Already patched or fixed upstream; leave the live add-on unchanged.
    try:
        patched = replace_once(text, ANCHOR, REPLACEMENT)
    except AnchorError as exc:
        raise ValueError(f"WorldQuestTracker {version(source)} changed {HELPER}: {exc}; "
                         "update worldquesttracker-race-minimap.py or retire it") from None
    shutil.copytree(source, destination)
    (destination / HELPER).write_bytes(patched.encode("utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        stage(args.source.resolve(), args.destination.resolve())
    except (ValueError, OSError) as exc:
        parser.exit(1, str(exc) + "\n")
