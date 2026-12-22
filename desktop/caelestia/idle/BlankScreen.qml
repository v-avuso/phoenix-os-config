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
    // Focus mode covers every output except the middle one and keeps it usable.
    property bool focusMode: false
    // Wake sources. Only real input wakes by default: an idle monitor
    // resume also fires when an app inhibits idle or starts audio.
    readonly property var wakeNormal: ({
            key: true,
            move: true,
            click: true,
            idleReturn: false
        })
    // Typing and a cursor drifting over a side screen keep focus mode.
    readonly property var wakeFocus: ({
            key: false,
            move: false,
            click: true,
            idleReturn: false
        })
    readonly property var wakeOn: focusMode ? wakeFocus : wakeNormal

    // Quickshell 0.3.1 signals lock start but not unlock, so a binding to
    // `locked` stays true forever after the first lock. Read it live instead.
    Connections {
        target: root.sessionLock

        function onLockStateChanged(): void {
            if (root.sessionLock.locked)
                root.restore();
        }
    }

    function activate(manual: bool, focus: bool): void {
        // A full blank takes over from focus mode, or idle would never cover the
        // middle output. Any other repeated activation changes nothing.
        if (root.sessionLock.locked || (root.active && (focus || !root.focusMode)))
            return;

        root.focusMode = focus;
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

    // With three or more outputs, focus mode keeps the middle one by position.
    function coveredScreens(): var {
        const screens = Quickshell.screens;
        if (!root.focusMode || screens.length < 3)
            return screens;
        const middle = [...screens].sort((a, b) => a.x - b.x)[Math.floor(screens.length / 2)];
        return screens.filter(screen => screen !== middle);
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
            root.activate(true, false);
        }

        function focus(): void {
            root.activate(true, true);
        }

        function restore(): void {
            root.restore();
        }
    }

    Variants {
        model: root.mapped ? root.coveredScreens() : []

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
            // The compositor hides the cursor only for the full blank's namespace.
            WlrLayershell.namespace: root.focusMode ? "phoenix-blank-focus" : "phoenix-blank"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.focusMode ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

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
                cursorShape: root.focusMode ? Qt.ArrowCursor : Qt.BlankCursor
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
