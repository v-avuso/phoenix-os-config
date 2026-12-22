#!/usr/bin/env python3
"""Check the locked idle schema, IPC route, overlay and wake behavior."""

import json
import os
import re
import pathlib
import subprocess
import sys
import tempfile

shell_source, quickshell_source, cli_source, patch_file, baseline_file, shell_package, blank_command, overlay_file = map(
    pathlib.Path, sys.argv[1:]
)


def block_after(source: str, marker: str) -> str:
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[opening + 1 : index]
    raise AssertionError(f"unterminated block: {marker}")

schema = (shell_source / "plugin/src/Caelestia/Config/generalconfig.hpp").read_text()
assert "CONFIG_PROPERTY(QVariant, idleAction" in schema
assert "CONFIG_PROPERTY(QVariant, returnAction" in schema
assert "onTimeout" not in schema and "onResume" not in schema

ipc_cli = (quickshell_source / "src/launch/parsecommand.cpp").read_text()
assert 'add_subcommand("ipc"' in ipc_cli and 'add_subcommand("call"' in ipc_cli
caelestia_cli = (cli_source / "src/caelestia/subcommands/shell.py").read_text()
assert '["qs", "-c", "caelestia", *args]' in caelestia_cli
assert 'self.shell("ipc", "call", *args)' in caelestia_cli

# Exercise the packaged executable without blanking the live desktop.
with tempfile.TemporaryDirectory(prefix="phoenix-blank-route-") as tmp:
    root = pathlib.Path(tmp)
    stub = root / "caelestia"
    stub.write_text(f"#!{sys.executable}\nimport json, os, sys\nopen(os.environ['BLANK_TEST_LOG'], 'w').write(json.dumps(sys.argv[1:]))\n")
    stub.chmod(0o755)
    command = root / "blank"
    script, replacements = re.subn(r"/nix/store/[^\s]+/bin/caelestia", str(stub), blank_command.read_text())
    assert replacements == 3
    command.write_text(script)
    command.chmod(0o755)
    log = root / "argv.json"
    for args, expected in (([], ["shell", "blank", "activate"]), (["off"], ["shell", "blank", "restore"]), (["focus"], ["shell", "blank", "focus"])):
        subprocess.run([str(command), *args], env={**os.environ, "BLANK_TEST_LOG": str(log)}, check=True)
        assert json.loads(log.read_text()) == expected
    print("blank: packaged activation/restoration use the Caelestia CLI IPC route once")

with tempfile.TemporaryDirectory(prefix="phoenix-idle-patch-") as tmp:
    root = pathlib.Path(tmp)
    target = root / "modules/IdleMonitors.qml"
    target.parent.mkdir()
    target.write_bytes((shell_source / "modules/IdleMonitors.qml").read_bytes())
    subprocess.run(
        ["patch", "-p1", "-d", str(root)],
        input=patch_file.read_bytes(),
        check=True,
    )
    qml = target.read_text()

packaged_modules = shell_package / "share/caelestia-shell/modules"
assert (packaged_modules / "IdleMonitors.qml").read_text() == qml
overlay = overlay_file.read_text()
assert (packaged_modules / "BlankScreen.qml").read_text() == overlay

baseline = json.loads(baseline_file.read_text())
timeout = baseline["general"]["idle"]["timeouts"][0]
assert timeout["timeout"] == 300
assert timeout["idleAction"] == "phoenix-blank"
assert timeout["returnAction"] == "phoenix-restore"
assert 'action === "phoenix-blank"' in qml and 'action === "phoenix-restore"' in qml
assert "blankScreen.activate(false, false)" in qml and "blankScreen.restoreAutomatic()" in qml
assert 'target: "blank"' in overlay and "root.activate(true, false)" in overlay and "root.activate(true, true)" in overlay
assert "model: root.mapped ? root.coveredScreens() : []" in overlay
assert "readonly property int fadeMs: 250" in overlay and "duration: root.fadeMs" in overlay
assert "id: unmap\n        interval: root.fadeMs" in overlay
assert "Component.onCompleted: shown = Qt.binding(() => root.active)" in overlay
assert "required property WlSessionLock sessionLock" in overlay and "required property bool locked" not in overlay
assert "root.sessionLock.locked" in block_after(overlay, "function activate(manual: bool, focus: bool)")
assert "sessionLock: root.lock.lock" in qml
assert "WlrLayershell.layer: WlrLayer.Overlay" in overlay
assert 'color: "black"' in overlay
assert "interval: 1000" in block_after(overlay, "Timer")
assert "onTriggered:" not in block_after(overlay, "Timer")

# The same wake handler receives native input from every cover.
for binding in ('root.wake("move")', 'onPressed: root.wake("click")', 'root.wake("key")', "event.isAutoRepeat",
                "onEntered: last = Qt.point(mouseX, mouseY)", ">= 2;"):
    assert binding in overlay
assert "readonly property var wakeOn: focusMode ? wakeFocus : wakeNormal" in overlay
focus_wake = block_after(overlay, "readonly property var wakeFocus")
assert "key: false" in focus_wake and "move: false" in focus_wake and "click: true" in focus_wake
assert 'root.focusMode ? "phoenix-blank-focus" : "phoenix-blank"' in overlay
assert "root.focusMode ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive" in overlay

functions = {
    name: block_after(overlay, signature)
    for name, signature in {
        "activate": "function activate(manual: bool, focus: bool)",
        "coveredScreens": "function coveredScreens()",
        "restore": "function restore()",
        "restoreAutomatic": "function restoreAutomatic()",
        "wake": "function wake(source: string)",
    }.items()
}
node_test = f"""
const assert = require('node:assert/strict');
const bodies = {json.dumps(functions)};
const root = {{ active: false, manual: false, mapped: false, sessionLock: {{ locked: false }},
  wakeOn: {{ key: true, move: true, click: true, idleReturn: false }} }};
const Quickshell = {{ screens: [{{ x: 2400 }}, {{ x: 0 }}, {{ x: 4800 }}] }};
const unmap = {{ running: false, stop() {{ this.running = false; }}, restart() {{ this.running = true; }} }};
const grace = {{
  running: false, starts: 0,
  start() {{ this.running = true; this.starts++; }},
  stop() {{ this.running = false; }},
}};
for (const [name, body] of Object.entries(bodies))
  root[name] = new Function('root', 'grace', 'unmap', 'Quickshell', ...(name === 'wake' ? ['source'] : ['manual', 'focus']), body).bind(null, root, grace, unmap, Quickshell);

root.activate(true);
assert.equal(root.active, true, 'manual activation blanks immediately');
root.wake('move');
assert.equal(root.active, true, 'movement during grace does not wake');
root.activate(true);
root.restoreAutomatic();
assert.equal(grace.starts, 1, 'repeated activation does not extend grace');
assert.equal(root.active, true, 'automatic resume does not cancel manual grace');
grace.running = false;
assert.equal(root.active, true, 'grace expiry alone does not wake');
root.wake('key');
assert.equal(root.active, false, 'next input wakes immediately');

root.activate(true);
root.restore();
assert.equal(root.active, false, 'explicit restore bypasses grace');
assert.equal(grace.running, false, 'restore clears grace');
root.activate(false);
assert.equal(root.active, true, 'automatic idle blanks immediately');
root.restoreAutomatic();
assert.equal(root.active, true, 'idle resume alone (inhibitor, audio) does not wake');
root.wake('click');
assert.equal(root.active, false, 'real input wakes an automatic blank without grace');
root.wakeOn.idleReturn = true;
root.activate(false);
root.restoreAutomatic();
assert.equal(root.active, false, 'idle resume wakes when that source is enabled');
root.wakeOn.idleReturn = false;
root.wakeOn.move = false;
root.activate(false);
root.wake('move');
assert.equal(root.active, true, 'a disabled source is ignored');
root.wake('click');
assert.equal(root.active, false, 'other sources still wake');
root.wakeOn.move = true;
root.sessionLock.locked = true;
root.activate(true);
assert.equal(root.active, false, 'locked sessions keep the lock screen');
// Quickshell 0.3.1 emits no change on unlock; activation must read live state.
root.sessionLock.locked = false;
root.activate(true);
assert.equal(root.active, true, 'manual blank works again after unlock');
root.restore();
assert.equal(root.mapped, true, 'covers stay mapped while fading out');
assert.equal(unmap.running, true, 'restore schedules unmapping after the fade');
root.activate(true);
assert.equal(unmap.running, false, 'reactivation during the fade keeps the covers');
root.restore(); unmap.running = false; root.mapped = false;
root.restore();
assert.equal(unmap.running, false, 'restore without covers schedules nothing');

root.activate(true, true);
assert.equal(root.focusMode, true, 'focus activation selects focus mode');
assert.deepEqual(root.coveredScreens().map(s => s.x), [0, 4800], 'focus mode keeps the middle output by position');
root.restore();
root.activate(true, false);
assert.equal(root.focusMode, false, 'a normal blank clears focus mode');
assert.equal(root.coveredScreens().length, 3, 'a normal blank covers every output');
root.restore(); root.focusMode = true;
Quickshell.screens = [{{ x: 0 }}, {{ x: 2400 }}];
assert.equal(root.coveredScreens().length, 2, 'focus mode with fewer than three outputs covers all');

Quickshell.screens = [{{ x: 0 }}, {{ x: 2400 }}, {{ x: 4800 }}];
root.active = false;
root.activate(true, true);
grace.running = false;
root.activate(true, true);
assert.equal(grace.running, false, 'repeated focus activation changes nothing');
root.activate(false, false);
assert.equal(root.focusMode, false, 'idle takes over from focus mode');
assert.equal(root.manual, false, 'and becomes an automatic blank');
assert.equal(root.coveredScreens().length, 3, 'so the middle output blanks too');
root.activate(true, true);
assert.equal(root.focusMode, false, 'focus mode does not uncover a full blank');
root.restore();
root.activate(true, true);
root.activate(true, false);
assert.equal(root.focusMode, false, 'a manual blank takes over from focus mode');
"""
subprocess.run(["node", "-e", node_test], check=True)
print("idle overlay, grace and restore fixtures passed")
