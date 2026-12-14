"""Stage the hide-active adapter by patching OPie at source landmarks.

Anchors are code fragments searched anywhere in the file, never line numbers.
Each must match exactly once, first verbatim, then ignoring indentation and
line-wrapping changes. A missing or ambiguous anchor fails closed with the
affected file instead of a silent partial patch."""
import argparse
import re
from pathlib import Path
import shutil

CORE = "OPieCore.lua"
BOOK = "Libs/ActionBook/ActionBook.lua"
EDITOR = "UI/Options/RingEdit.lua"
# Each file's marker exists only after its patch; all three mean already staged.
MARKERS = {
    CORE: "function api:SetPhoenixHideActive(",
    BOOK: "local hiddenAction, hiddenToken",
    EDITOR: 'shTrim ~= "hide-active"',
}


class AnchorError(ValueError):
    """An expected OPie source landmark is missing or ambiguous."""


def loose_pattern(anchor):
    """Match anchor tokens exactly while tolerating reindentation and line wrapping."""
    parts = []
    for part in re.split(r"(\s+)", anchor):
        if not part:
            continue
        if not part.isspace():
            parts.append(re.escape(part))
        elif "\n" in part:
            parts.append(r"[ \t]*\n\s*")
        elif parts:
            parts.append(r"\s+")
        else:
            parts.append(r"[ \t]+")  # Leading indentation must stay on its line.
    return re.compile("".join(parts))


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


def patch_book(book):
    book = replace_once(book, "\twipe(outCount) wipe(onStack)",
        "\tlocal hiddenAction, hiddenToken\n\twipe(outCount) wipe(onStack)")
    book = replace_once(book, """\t\t\tif (check1 == nil or KR:RunAttribute("EvaluateCmdOptions", check1) or "hide") ~= "hide" and
\t\t\t   (check2 == nil or KR:RunAttribute("EvaluateCmdOptions", check2) or "hide") ~= "hide" then
""", """\t\t\tlocal actionVisible = (check1 == nil or KR:RunAttribute("EvaluateCmdOptions", check1) or "hide") ~= "hide"
\t\t\tlocal visibility = actionVisible and (check2 == nil or KR:RunAttribute("EvaluateCmdOptions", check2) or "hide")
\t\t\tif actionVisible and visibility == "hide-active" then
\t\t\t\tlocal mode = metadata["prMode-" .. tok] or 0
\t\t\t\tif i == 1 and not hiddenAction and not collections[aid] and mode % 4 == 1 then
\t\t\t\t\thiddenAction, hiddenToken = aid, tok
\t\t\t\tend
\t\t\telseif actionVisible and visibility ~= "hide" then
""")
    return replace_once(book, 'return ret, metadata["openAction-" .. root]',
        'return ret, metadata["openAction-" .. root], hiddenAction, hiddenToken')


def patch_core(core):
    core = replace_once(core, 'local firstFC, root, colData = nil, ..., AB:RunAttribute("GetCollectionContent", ...)',
        """local root = ...
\t\t\tlocal colData, _, hiddenAction, hiddenToken = AB:RunAttribute("GetCollectionContent", root)
\t\t\tlocal firstFC""")
    core = replace_once(core, "return collections[root][0], firstFC",
        "return collections[root][0], firstFC, hiddenAction, hiddenToken")
    core = replace_once(core, "local openAction, firstFC =",
        "local openAction, firstFC, hiddenAction, hiddenToken =")
    core = replace_once(core, "\t\t\tfastClickCA = fastClick and ring.CenterAction\n\n",
        """\t\t\tfastClickCA = fastClick and ring.CenterAction
\t\t\tif PhoenixHideActive and hiddenAction and not AI_NoPointer and openCause == "primary-binding" then
\t\t\t\tlocal centerIndex = -2
\t\t\t\tif openCollection == emptyTable then
\t\t\t\t\topenCollection, ctokens[cid] = newtable(), newtable()
\t\t\t\t\tcollections[cid] = openCollection
\t\t\t\tend
\t\t\t\topenCollection[centerIndex], ctokens[cid][centerIndex] = hiddenAction, hiddenToken
\t\t\t\tfastClick, fastClickCA = centerIndex, centerIndex
\t\t\t\tAIP_ActionFirstUp = AIP_ActionFirstUp or (AIP_Action ~= "use" and "useFC") or nil
\t\t\tend

""")
    core = replace_once(core, "local armMotionFC = fastClick and ring.MotionAction and true",
        "local armMotionFC = fastClick and fastClick > 0 and ring.MotionAction and true")
    core = replace_once(core, "if not openCollection[1] or AI_NoPointer then return nil end",
        "if (not openCollection[1] and fastClickCA ~= -2) or AI_NoPointer then return nil end")
    core = replace_once(core, "if radius > 2500 then", "if radius > 2500 and openCollection[1] then")
    core = replace_once(core, "if radius >= 40 then", "if radius >= 40 and openCollection[1] then")
    core = replace_once(core, "\t\t\tlocal pureToken =",
        """\t\t\tif pureSlice == -2 and interactionSource ~= "primary-binding" then
\t\t\t\treturn false
\t\t\tend
\t\t\tlocal pureToken =""")
    core = replace_once(core, "shouldUpdateFastClick and (activeRing.CenterAction",
        "pureSlice ~= -2 and shouldUpdateFastClick and (activeRing.CenterAction")
    core = replace_once(core, 'if button == "useFC" and not (isFC and slice) then',
        """if slice == -2 and (down or not isActiveRingTriggerClick) then
\t\t\t\t\treturn false
\t\t\t\tend
\t\t\t\tif button == "useFC" and not (isFC and slice) then""")
    core = replace_once(core, "if aidx then", "if aidx and aidx > 0 then")
    core = replace_once(core, 'ring.action, fastClick, fastSwitch and true, modLockState)',
        'ring.action, fastClick ~= -2 and fastClick or nil, fastSwitch and true, modLockState)')
    return replace_once(core, "\n-- Public API\n", """
-- Public API
function api:SetPhoenixHideActive(enabled)
\tif InCombatLockdown() then return false end
\tcoreEnvW.PhoenixHideActive = enabled == true
\treturn true
end
""")


def patch_editor(editor):
    return replace_once(editor, 'shTrim ~= "hide" and shTrim ~= "show"',
        'shTrim ~= "hide" and shTrim ~= "show" and shTrim ~= "hide-active"')


def version(source):
    for toc in sorted(source.glob("*.toc")):
        for line in toc.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("## Version:"):
                return line.split(":", 1)[1].strip()
    return "(unknown version)"


def stage(source, destination):
    if destination == source or source in destination.parents:
        raise ValueError("Use a separate destination outside the source add-on")
    patches = ((CORE, patch_core), (BOOK, patch_book), (EDITOR, patch_editor))
    texts = {name: (source / name).read_text(encoding="utf-8") for name, _ in patches}
    marked = {name for name, text in texts.items() if MARKERS[name] in text}
    if len(marked) == len(patches):
        return  # Already patched; the caller leaves the live add-on unchanged.
    if marked:
        raise ValueError("OPie is partially patched (" + ", ".join(sorted(marked))
                         + "); reinstall OPie before patching")
    patched = {}
    for name, patch in patches:
        try:
            patched[name] = patch(texts[name]).encode("utf-8")
        except AnchorError as exc:
            raise ValueError(f"OPie {version(source)} changed {name}: {exc}; "
                             "update stage-opie.py anchors") from None
    shutil.copytree(source, destination)
    for name, data in patched.items():
        (destination / name).write_bytes(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        stage(args.source.resolve(), args.destination.resolve())
    except (ValueError, OSError) as exc:
        parser.exit(1, str(exc) + "\n")
