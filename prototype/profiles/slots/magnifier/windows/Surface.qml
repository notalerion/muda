// SPDX-License-Identifier: GPL-3.0-or-later
// The strip of the magnifier: smaller, how large, larger, close
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WKeyPanel {
    id: root

    slot: "magnifier"
    side: "top"
    passive: true
    zoom: Math.max(1, root.services.magnifier.zoom)
    seen: root.services.magnifier.pointer

    // The seen part moves with the pointer, the strip does not: it goes, and the next key brings it back
    Timer {
        id: goAway

        running: root.open && !over.hovered
        interval: 4000
        onTriggered: root.dismiss()
    }

    Connections {
        target: root.services.magnifier

        function onZoomChanged(): void {
            if (root.open)
                goAway.restart();
        }
    }

    HoverHandler {
        id: over
    }

    card: Rectangle {
        implicitWidth: row.width
        implicitHeight: 48
        width: implicitWidth
        height: 48
        color: Looks.colors.bgPanelBody

        Row {
            id: row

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
    }
}
