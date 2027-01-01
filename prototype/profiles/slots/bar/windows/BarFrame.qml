// SPDX-License-Identifier: GPL-3.0-or-later
// From: BarPopup.qml and TaskPreview.qml, which had it both (end-4/dots-hyprland modules/waffle/bar, GPL-3.0)
// The window of a flyout at the bar: a card with its shadow that slides out of the edge
import QtQuick
import Quickshell
import "../../../styles/windows"

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    property Item anchorItem: null
    property bool barAtBottom: Looks.tokens?.bottom !== false
    property alias way: motion
    property alias area: whole
    property alias card: ground
    property alias under: below.data
    default property alias content: ground.data
    readonly property int edge: 13

    signal pressedBeside()

    color: "transparent"
    implicitWidth: ground.implicitWidth + root.edge * 2
    implicitHeight: ground.implicitHeight + root.edge * 2

    anchor {
        // qmllint disable incompatible-type
        item: root.anchorItem
        gravity: root.barAtBottom ? Edges.Top : Edges.Bottom
        edges: root.barAtBottom ? Edges.Top : Edges.Bottom
        // qmllint enable incompatible-type
    }

    PanelMotion {
        id: motion
    }

    MouseArea {
        id: whole

        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onPressed: root.pressedBeside()

        Item {
            id: below

            anchors.fill: parent
        }

        Item {
            anchors.fill: parent
            opacity: motion.fade
            transform: Translate {
                y: (1 - motion.progress) * (root.barAtBottom ? 16 : -16)
            }

            WAmbientShadow {
                target: ground
            }

            Rectangle {
                id: ground

                anchors {
                    left: parent.left
                    right: parent.right
                    top: root.barAtBottom ? undefined : parent.top
                    bottom: root.barAtBottom ? parent.bottom : undefined
                    margins: root.edge
                }
                color: Looks.colors.bg1Base
                radius: Looks.radius.large
                border {
                    width: 1
                    color: Looks.colors.bg0Border
                }
            }
        }
    }
}
