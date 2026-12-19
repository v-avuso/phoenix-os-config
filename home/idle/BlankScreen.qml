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
    // Covers stay mapped while fading out; `active` alone drives the fade.
    property bool mapped: false
    readonly property int fadeMs: 250
    // Wake sources. Only real input wakes by default: an idle monitor
    // resume also fires when an app inhibits idle or starts audio.
    readonly property var wakeOn: ({
            key: true,
            move: true,
            click: true,
            idleReturn: false
        })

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
        unmap.stop();
        root.mapped = true;
        root.active = true;
    }

    function restore(): void {
        root.active = false;
        root.manual = false;
        grace.stop();
        if (root.mapped)
            unmap.restart();
    }

    function restoreAutomatic(): void {
        if (root.wakeOn.idleReturn && !root.manual)
            root.restore();
    }

    function wake(source: string): void {
        if (root.active && root.wakeOn[source] && !grace.running)
            root.restore();
    }

    Timer {
        id: grace
        interval: 1000
    }

    Timer {
        id: unmap
        interval: root.fadeMs
        onTriggered: root.mapped = false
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
        model: root.mapped ? Quickshell.screens : []

        PanelWindow {
            required property ShellScreen modelData

            screen: modelData
            color: "transparent"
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

            Rectangle {
                id: cover

                property bool shown: false

                anchors.fill: parent
                color: "black"
                opacity: shown ? 1 : 0
                // Start transparent, then follow `active` so mapping fades in.
                Component.onCompleted: shown = Qt.binding(() => root.active)

                Behavior on opacity {
                    NumberAnimation {
                        duration: root.fadeMs
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                focus: true
                cursorShape: Qt.BlankCursor
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons

                // Compositors resend pointer enter/motion at an unchanged spot
                // when surfaces change underneath. Only a real move wakes.
                property point last: Qt.point(-1, -1)

                onEntered: last = Qt.point(mouseX, mouseY)
                onPositionChanged: mouse => {
                    const moved = last.x >= 0 && Math.abs(mouse.x - last.x) + Math.abs(mouse.y - last.y) >= 2;
                    last = Qt.point(mouse.x, mouse.y);
                    if (moved)
                        root.wake("move");
                }
                onPressed: root.wake("click")
                onWheel: wheel => {
                    wheel.accepted = true;
                    root.wake("move");
                }
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        root.wake("key");
                }
            }
        }
    }
}
