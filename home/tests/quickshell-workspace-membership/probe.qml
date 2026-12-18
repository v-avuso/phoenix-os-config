// Moves one probe window between two workspaces after requesting a client
// snapshot, so the snapshot reply can be older than the move event. Every
// trial must leave the window in exactly one workspace's toplevel list.
import QtQuick
import Quickshell
import Quickshell.Hyprland

ShellRoot {
    readonly property string address: Quickshell.env("PROBE_ADDRESS")
    readonly property var targets: [Quickshell.env("PROBE_WS_A"), Quickshell.env("PROBE_WS_B")]
    property int trial: 0
    property int leaks: 0

    function members(): list<string> {
        return Hyprland.workspaces.values
            .filter(ws => ws.toplevels.values.some(t => t.lastIpcObject.class === "phoenix-qs-probe"))
            .map(ws => ws.name);
    }

    Timer {
        interval: 250
        running: root.trial <= 40
        repeat: true
        onTriggered: {
            if (trial > 0) {
                const m = members();
                if (m.length !== 1) {
                    leaks++;
                    console.warn(`LEAK trial ${trial}: ${m.join(",")}`);
                }
            }
            if (trial === 40) {
                console.info(`RESULT leaks=${leaks}`);
                Qt.exit(leaks ? 1 : 0);
                return;
            }
            trial++;
            Hyprland.refreshToplevels();
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${targets[trial % 2]}", follow = false, window = "address:${address}" })`);
        }
    }

    id: root
}
