// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The parts of one side of the taskbar, to be dragged into another order
InnerRow {
    id: root

    property var order: []
    property var names: ({})
    property string held: ""
    property var shown: root.order

    signal picked(order: var)

    onOrderChanged: root.shown = root.order
    height: 62

    Row {
        id: row

        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: root.order.length

            Rectangle {
                id: chip

                required property int index
                readonly property string part: root.shown[chip.index] ?? ""

                width: word.implicitWidth + 20
                height: 32
                radius: 4
                color: (chip.part === root.held ? root.page?.kit?.accent : area.containsMouse ? root.page?.kit?.cardHover : root.page?.kit?.inputBg) ?? "#2d2d2d"
                border.width: 1
                border.color: root.page?.kit?.inputBorder ?? "#3d3d3d"

                Label {
                    id: word

                    anchors.centerIn: parent
                    page: root.page
                    font.pixelSize: 12
                    text: root.names[chip.part] ?? chip.part
                    color: (chip.part === root.held ? root.page?.kit?.accentFg : root.page?.kit?.fg) ?? "#ffffff"
                }
                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.OpenHandCursor
                    onPressed: root.held = chip.part
                    onPositionChanged: event => {
                        if (root.held === "")
                            return;
                        const over = row.childAt(area.mapToItem(row, event.x, 0).x, row.height / 2);
                        const to = over && "index" in over ? over.index : -1;
                        if (to < 0 || root.shown[to] === root.held)
                            return;
                        const next = root.shown.filter(p => p !== root.held);
                        next.splice(to, 0, root.held);
                        root.shown = next;
                    }
                    onReleased: {
                        root.held = "";
                        root.picked(root.shown);
                    }
                    onCanceled: {
                        root.held = "";
                        root.shown = root.order;
                    }
                }
            }
        }
    }
}
