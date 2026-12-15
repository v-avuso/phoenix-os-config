"""Stage ElvUI_ToxiUI with secret spec icons skipped in its Damage Meter skin.

Since WoW 12.1.x Blizzard's Damage Meter `specIconID` is a secret value. ToxiUI
7.6.4 indexes a lookup table with it, which raises on every meter refresh and
floods the UI error handler. The patch skips the spec lookup for secret values,
so rows fall back to ToxiUI's class icons. Upstream commit 56d76867 replaces the
lookup; once an installed release carries it, this adapter does nothing.

The anchor is a code fragment searched anywhere in the file, never a line
number. It must match exactly once, first verbatim, then ignoring indentation
and line wrapping. A missing or ambiguous anchor fails closed."""
import argparse
import re
from pathlib import Path
import shutil

SKIN = "Modules/Skins/DamageMeter.lua"
MARKER = "-- Phoenix: secret specIconID"
UPSTREAM_FIX = "GetPlayerSpecID"
# One-line anchor and replacement keep the file's own (CRLF) line endings intact.
ANCHOR = "if hasSpecIcons and content.specIconID then"
REPLACEMENT = ("if hasSpecIcons and content.specIconID"
               " and not (issecretvalue and issecretvalue(content.specIconID)) then " + MARKER)


class AnchorError(ValueError):
    """The expected ToxiUI source landmark is missing or ambiguous."""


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
    text = (source / SKIN).read_bytes().decode("utf-8")
    if MARKER in text or UPSTREAM_FIX in text:
        return  # Already patched or fixed upstream; leave the live add-on unchanged.
    try:
        patched = replace_once(text, ANCHOR, REPLACEMENT)
    except AnchorError as exc:
        raise ValueError(f"ElvUI_ToxiUI {version(source)} changed {SKIN}: {exc}; "
                         "update toxiui-damage-meter.py or retire it") from None
    shutil.copytree(source, destination)
    (destination / SKIN).write_bytes(patched.encode("utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        stage(args.source.resolve(), args.destination.resolve())
    except (ValueError, OSError) as exc:
        parser.exit(1, str(exc) + "\n")
