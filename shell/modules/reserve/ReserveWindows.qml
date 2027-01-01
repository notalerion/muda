// SPDX-License-Identifier: GPL-3.0-or-later
// From: ReserveHost.qml, its windows
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.look
import qs.services

Scope {
    id: root

    required property var host

    function screenOf(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0] ?? null;
    }

    // Takes no keys: somebody is typing right now
    LazyLoader {
        active: root.host.telling && Reserve.panel === "" && !Reserve.ending

        PanelWindow {
            screen: root.screenOf(root.host.mainScreen)
            anchors {
                right: !Look.nothing
                bottom: !Look.nothing
                top: Look.nothing
            }
            margins {
                right: 12
                bottom: 12
                top: 14
            }
            implicitWidth: told.width
            implicitHeight: told.height
            color: "transparent"
            exclusiveZone: 0 // no window moves for it
            WlrLayershell.namespace: "muda-reserve"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            ReserveCard {
                id: told

                kind: "told"
                onClosed: root.host.telling = false
                onMore: {
                    root.host.telling = false;
                    Reserve.togglePanel(root.host.mainScreen, Reserve.panelEdge);
                }
            }
        }
    }

    LazyLoader {
        active: Reserve.panel !== "" && !Look.own

        PanelWindow {
            id: panel

            readonly property string edge: Reserve.panelEdge

            screen: root.screenOf(Reserve.panel)
            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }
            color: "transparent"
            WlrLayershell.namespace: "muda-reserve-panel"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            MouseArea {
                anchors.fill: parent
                onPressed: Reserve.panel = ""
            }

            ReserveCard {
                kind: "panel"
                x: panel.edge === "left" ? 12 : parent.width - width - 12
                y: panel.edge === "top" ? 12 : parent.height - height - 12
                focus: true
                Keys.onEscapePressed: Reserve.panel = ""
                onClosed: Reserve.panel = ""
            }
        }
    }

    // The last minute, on every screen: nobody may miss it. The place to save stays free
    Variants {
        model: Reserve.ending ? Quickshell.screens : []

        PanelWindow {
            required property ShellScreen modelData

            screen: modelData
            anchors.top: true
            margins.top: 24
            implicitWidth: last.width
            implicitHeight: last.height
            color: "transparent"
            exclusiveZone: 0 // no window moves for it
            WlrLayershell.namespace: "muda-reserve"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            ReserveCard {
                id: last

                kind: "end"
            }
        }
    }
}
