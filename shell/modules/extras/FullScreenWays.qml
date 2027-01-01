// SPDX-License-Identifier: GPL-3.0-or-later
// Over a window that fills the screen by a key of ours: how to get out, said once, and a cross at the upper edge.
// New: looked at the corners of Extras.qml; end4 and caelestia have nothing of it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look

Variants {
    id: root

    required property var ways

    model: Quickshell.screens.filter(s => root.ways?.on(s.name))

    Scope {
        id: here

        required property ShellScreen modelData
        readonly property var win: root.ways?.on(here.modelData.name) ?? null
        readonly property bool hasCross: here.win !== null && !here.win.plays

        LazyLoader {
            active: here.win !== null && root.ways.begun === here.win.address

            ShortSign {
                screen: here.modelData
                line: root.ways.key === "" ? "" : Tr.tr("Press %1 to leave the full screen").arg(root.ways.key)
                more: here.hasCross ? Tr.tr("Or rest the pointer in the middle of the upper edge") : ""
            }
        }

        LazyLoader {
            active: here.hasCross

            PanelWindow {
                id: edge

                property bool open: false

                screen: here.modelData
                anchors.top: true
                implicitWidth: Math.round(here.modelData.width / 4)
                implicitHeight: 64
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "muda-full-screen-edge"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {
                    width: edge.width
                    height: edge.open ? edge.height : 1
                }

                HoverHandler {
                    id: over

                    onHoveredChanged: {
                        if (!hovered)
                            edge.open = false;
                    }
                }
                Timer {
                    interval: 400
                    running: over.hovered && !edge.open
                    onTriggered: edge.open = true
                }

                Rectangle {
                    id: cross

                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 10
                    width: 44
                    height: 44
                    radius: 22
                    visible: edge.open
                    color: press.hovered ? Look.button : Look.bg
                    border.width: 1
                    border.color: Look.line
                    Accessible.role: Accessible.Button
                    Accessible.name: Tr.tr("Leave the full screen")

                    LookIcon {
                        anchors.centerIn: parent
                        name: "close"
                        color: press.hovered ? Look.buttonFg : Look.fg
                    }
                    HoverHandler {
                        id: press
                    }
                    TapHandler {
                        onTapped: root.ways.leave(here.win.address)
                    }
                }
            }
        }
    }
}
