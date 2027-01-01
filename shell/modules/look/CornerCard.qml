// SPDX-License-Identifier: GPL-3.0-or-later
// From: ReportsCard.qml and WhatsNewHost.qml, which had it each for itself
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.nexus
import qs.services

LazyLoader {
    id: root

    property bool wanted: false
    property bool overWindows: false
    property bool crossed: false
    property string name: ""
    property string title: ""
    property int lasts: 60000
    property Component body: null

    readonly property ShellScreen place: Quickshell.screens.find(s => s.name === SettingsKit.services?.displays?.main) ?? Quickshell.screens[0] ?? null
    readonly property bool windowsThere: Hypr.monitorFor(root.place)?.activeWorkspace?.toplevels.values.length > 0

    signal closed

    active: Boolean(root.wanted && root.place && (root.overWindows || !root.windowsThere))

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        screen: root.place
        anchors {
            left: true
            bottom: true
        }
        margins {
            left: 16
            bottom: 16
        }
        implicitWidth: 400
        implicitHeight: card.height
        color: "transparent"
        WlrLayershell.namespace: root.name
        WlrLayershell.layer: root.overWindows ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Timer {
            interval: root.lasts
            running: !over.hovered
            onTriggered: root.closed()
        }

        LookCard {
            id: card

            width: parent.width
            pad: 20
            padTop: 20
            spacing: 16
            title: root.title

            Loader {
                width: parent.width
                sourceComponent: root.body
            }

            data: [
                HoverHandler {
                    id: over
                },
                LookButton {
                    visible: root.crossed
                    anchors.right: parent?.right
                    anchors.top: parent?.top
                    anchors.margins: 12
                    width: height
                    plain: true
                    icon: "close"
                    onClicked: root.closed()
                }
            ]
        }
    }
}
