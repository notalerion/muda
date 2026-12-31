// SPDX-License-Identifier: GPL-3.0-only
// Catches the click beside an open panel, on every screen. It goes the moment the panel is told to close, not when the panel has
// finished its way out: on a busy computer that way takes seconds, and until then every press would end here.
// New: looked at HyprlandFocusGrab of Quickshell, which also takes the keyboard from the window behind.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property ShellScreen screen
    required property string slot
    required property bool open
    required property var bus
    property rect panel
    property bool wholeScreen: false
    property bool overBar: false
    property string ending: ""

    readonly property PanelWindow ownCatcher: catchers.instances.find(c => c.screen === root.screen) ?? null
    readonly property size area: Qt.size(root.ownCatcher?.width ?? 0, root.ownCatcher?.height ?? 0)
    property bool due: false

    signal pressed()

    onOpenChanged: root.due = false

    Timer {
        id: afterTheWayIn

        interval: 300
        running: root.open
        onTriggered: root.due = true
    }

    Connections {
        target: root.open ? root.bus : null

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (isOpen && screenName !== "" && screenName !== root.screen.name)
                root.pressed();
        }
    }

    Variants {
        id: catchers

        model: root.open && root.due ? Quickshell.screens.filter(s => !root.wholeScreen || s !== root.screen) : []

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: catcher

            required property ShellScreen modelData
            readonly property rect hole: catcher.modelData === root.screen ? root.panel : Qt.rect(0, 0, 0, 0)

            screen: catcher.modelData
            color: "transparent"
            exclusiveZone: 0

            mask: Region {
                width: catcher.width
                height: catcher.height

                Region {
                    x: catcher.hole.x
                    y: catcher.hole.y
                    width: catcher.hole.width
                    height: catcher.hole.height
                    intersection: Intersection.Subtract
                }
            }

            WlrLayershell.namespace: `muda-proto-${root.slot}-backdrop${root.ending}`
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: root.overBar ? ExclusionMode.Ignore : ExclusionMode.Normal
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: root.pressed()
            }
        }
    }
}
