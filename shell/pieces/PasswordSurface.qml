// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/polkit, where each style had its own
// The question for a password without a look: on one screen, which keeps it and the keyboard; the others get dark. The engine
// owns the only PolkitAgent and the answer (services.polkit), here is only when the window stands. `content` is a PasswordContent.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    required property Component content
    required property string surfaceNamespace
    required property int leaveTime
    property color dim: "#b3000000"

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    property bool busOpen: false
    readonly property bool wanted: root.committed && !root.services?.session?.locked && Boolean(root.services?.polkit?.active || root.busOpen)

    property string speaker: ""
    property bool open: false
    property bool leaving: false

    function chooseSpeaker(): void {
        const names = Quickshell.screens.map(s => s.name);
        const focused = String(root.services.wm.focusedMonitor ?? "");
        root.speaker = names.includes(focused) ? focused : root.services.displays.main || (names[0] ?? "");
    }

    function sync(): void {
        if (root.open === root.wanted)
            return;
        if (root.wanted)
            root.chooseSpeaker();
        root.leaving = !root.wanted;
        root.open = root.wanted;
    }

    function closeOnBus(): void {
        if (!root.busOpen)
            return;
        root.busOpen = false;
        root.bus.close("polkit", "");
    }

    function dismiss(): void {
        root.services.polkit.cancel();
        root.closeOnBus();
    }

    Component.onCompleted: root.sync()
    onWantedChanged: root.sync()
    onCommittedChanged: {
        if (!root.committed)
            root.busOpen = false;
    }

    Timer {
        interval: root.leaveTime
        running: root.leaving
        onTriggered: root.leaving = false
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            if (root.open && !Quickshell.screens.some(s => s.name === root.speaker))
                root.chooseSpeaker();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "polkit")
                root.busOpen = isOpen;
        }
    }

    Loader {
        active: root.open || root.leaving

        sourceComponent: Variants {
            model: Quickshell.screens

            // qmllint disable uncreatable-type
            delegate: PanelWindow {
                // qmllint enable uncreatable-type
                id: win

                required property ShellScreen modelData
                readonly property bool speaks: root.speaker === "" || win.modelData.name === root.speaker
                // The motion begins with a window that is on the screen, or its first part is never seen
                property bool ready: false
                readonly property bool shown: root.open && win.ready

                screen: win.modelData
                color: "transparent"

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                WlrLayershell.namespace: root.surfaceNamespace
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.keyboardFocus: win.speaks && root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                FrameAnimation {
                    running: !win.ready && win.backingWindowVisible
                    onTriggered: {
                        if (currentFrame >= 2)
                            win.ready = true;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    visible: !win.speaks
                    color: root.dim
                    opacity: win.shown ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: root.leaveTime
                        }
                    }
                }

                Loader {
                    id: talk

                    anchors.fill: parent
                    focus: true
                    active: win.speaks
                    sourceComponent: root.content
                    onLoaded: talk.item.shown = Qt.binding(() => win.shown)
                }

                Connections {
                    target: talk.item

                    function onDismissRequested(): void {
                        root.dismiss();
                    }
                }
            }
        }
    }
}
