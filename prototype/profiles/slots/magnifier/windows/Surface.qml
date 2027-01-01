// SPDX-License-Identifier: GPL-3.0-or-later
// The strip of the magnifier: smaller, how large, larger, close
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

WKeyPanel {
    id: root

    slot: "magnifier"
    side: "top"
    passive: true
    zoom: Math.max(1, root.services.magnifier.zoom)
    seen: root.services.magnifier.pointer

    // The seen part moves with the pointer, the strip does not: it goes, and the next key brings it back
    GoesAway {
        panel: root
        hovered: root.hovered
        sign: root.services.magnifier.zoom
        interval: 4000
    }

    card: Rectangle {
        implicitWidth: Math.max(row.width, hint.visible ? hint.implicitWidth + 24 : 0)
        implicitHeight: hint.visible ? 72 : 48
        width: implicitWidth
        height: implicitHeight
        color: Looks.colors.bgPanelBody

        Row {
            id: row

            anchors.horizontalCenter: parent.horizontalCenter
            padding: 4
            spacing: 2

            Repeater {
                model: [{ icon: "zoom-out", by: -1, text: "Zoom out" }, { icon: "", by: 0, text: "" }, { icon: "zoom-in", by: 1, text: "Zoom in" }, { icon: "dismiss", by: 0, text: "Close" }]

                Item {
                    id: part

                    required property var modelData

                    width: part.modelData.icon === "" ? 60 : 40
                    height: 40

                    WText {
                        anchors.centerIn: parent
                        visible: part.modelData.icon === ""
                        text: `${Math.round(root.services.magnifier.zoom * 100)}%`
                    }

                    WPanelIconButton {
                        visible: part.modelData.icon !== ""
                        iconName: part.modelData.icon
                        iconSize: part.modelData.icon === "dismiss" ? 14 : 18
                        onClicked: root.services.magnifier.step(part.modelData.by)

                        WToolTip {
                            text: root.tr(part.modelData.text)
                        }
                    }
                }
            }
        }

        WText {
            id: hint

            anchors.horizontalCenter: parent.horizontalCenter
            y: 46
            visible: text !== ""
            text: root.services.magnifier.wayOut
            color: Looks.colors.subfg
        }
    }
}
