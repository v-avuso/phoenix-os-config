pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    required property WlSessionLock sessionLock
    property bool active: false
    property bool manual: false

    // Quickshell 0.3.1 signals lock start but not unlock, so a binding to
    // `locked` stays true forever after the first lock. Read it live instead.
    Connections {
        target: root.sessionLock

        function onLockStateChanged(): void {
            if (root.sessionLock.locked)
                root.restore();
        }
    }

    function activate(manual: bool): void {
        if (root.active || root.sessionLock.locked)
            return;

        root.manual = manual;
        if (manual)
            grace.start();
        root.active = true;
    }

    function restore(): void {
        root.active = false;
        root.manual = false;
        grace.stop();
    }

    function restoreAutomatic(): void {
        if (!root.manual)
            root.restore();
    }

    function wake(): void {
        if (root.manual && !grace.running)
            root.restore();
    }

    Timer {
        id: grace
        interval: 1000
    }

    IpcHandler {
        target: "blank"

        function activate(): void {
            root.activate(true);
        }

        function restore(): void {
            root.restore();
        }
    }

    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            required property ShellScreen modelData

            screen: modelData
            color: "black"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "phoenix-blank"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea {
                anchors.fill: parent
                focus: true
                cursorShape: Qt.BlankCursor
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons

                onPositionChanged: root.wake()
                onPressed: root.wake()
                onWheel: wheel => {
                    wheel.accepted = true;
                    root.wake();
                }
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        root.wake();
                }
            }
        }
    }
}
