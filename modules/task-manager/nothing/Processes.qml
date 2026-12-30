// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var columns: monitor?.columns ?? []
    readonly property int cell: Math.max(78, Math.min(112, Math.floor((width - 220) / Math.max(1, columns.length))))
    readonly property int nameWidth: width - 40 - columns.length * cell

    Item {
        id: head

        x: 16
        width: parent.width - 40
        height: 84

        Words {
            x: 12
            y: 56
            ui: root.ui
            size: 11
            mono: true
            color: root.monitor?.sortBy === "name" ? root.ui.text : root.ui?.dim ?? "white"
            text: root.monitor?.tr("Name") ?? ""

            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: root.monitor.sort("name")
            }
        }

        Repeater {
            model: root.columns.length

            Item {
                id: total

                required property int index
                readonly property var column: root.columns[index] ?? ({ id: "", title: "", total: "" })
                readonly property bool sorted: root.monitor?.sortBy === column.id

                x: root.nameWidth + index * root.cell
                width: root.cell
                height: 80

                Digits {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 14
                    ui: root.ui
                    size: 32
                    color: parseInt(total.column.total) >= 90 ? root.ui.red : root.ui.text
                    text: total.column.total
                }

                Words {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 56
                    ui: root.ui
                    size: 11
                    mono: true
                    color: total.sorted ? root.ui.text : root.ui.dim
                    text: total.column.title
                }

                Rectangle {
                    visible: total.sorted
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 75
                    width: 4
                    height: 4
                    radius: 2
                    color: root.ui.text
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.monitor.sort(total.column.id)
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.ui?.line ?? "transparent"
        }
    }

    ListView {
        id: list

        x: 16
        anchors.top: head.bottom
        anchors.topMargin: 4
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: parent.width - 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        // Rows come and go at the end only and look up what they show. A list as model would build
        // every row again each second, and a click between press and release would be lost.
        model: ListModel {
            readonly property int wanted: root.monitor?.rows.length ?? 0

            function fit(): void {
                while (count < wanted)
                    append({ slot: 0 });
                if (count > wanted)
                    remove(wanted, count - wanted);
            }

            onWantedChanged: fit()
            Component.onCompleted: fit()
        }
        ScrollBar.vertical: Bar {
            ui: root.ui
        }

        delegate: Item {
            id: row

            required property int index
            readonly property var item: root.monitor?.rows[index] ?? ({ type: "head", key: "", label: "" })
            readonly property bool title: item.type === "head"
            readonly property bool numbers: item.type === "task" || item.type === "part"
            readonly property bool current: !title && root.monitor.selected === item.key

            width: head.width
            height: title ? 40 : 32

            Rectangle {
                anchors.fill: parent
                visible: !row.title && (rowMouse.containsMouse || row.current)
                radius: 10
                color: root.ui.hover
                border.width: row.current ? 1 : 0
                border.color: root.ui.text
            }

            Words {
                visible: row.title
                x: 12
                y: 18
                ui: root.ui
                size: 11
                mono: true
                color: root.ui.dim
                font.capitalization: Font.AllUppercase
                text: row.item.label
            }

            Image {
                visible: row.item.type === "task"
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                sourceSize: Qt.size(40, 40)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.type === "task" ? row.item.icon : ""
            }

            Words {
                visible: !row.title
                x: 44
                width: root.nameWidth - x - 8
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                color: row.item.type === "task" ? root.ui.text : root.ui.dim
                text: row.item.type === "task" && row.item.count > 1 ? `${row.item.label}  ${row.item.count}` : row.item.label
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                enabled: !row.title
                onPressed: {
                    root.ui.takeKeys();
                    root.monitor.selected = row.item.key;
                }
                onDoubleClicked: if (row.item.canOpen)
                    root.monitor.toggle(row.item.key)
            }

            Repeater {
                model: row.numbers ? root.columns.length : 0

                Rectangle {
                    id: number

                    required property int index
                    readonly property string column: root.columns[index]?.id ?? "cpu"
                    readonly property int heat: root.monitor.heat(row.item, column)

                    x: root.nameWidth + index * root.cell + 4
                    y: 4
                    width: root.cell - 6
                    height: 24
                    radius: 12
                    color: root.ui.heat[heat]

                    Words {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 11
                        mono: true
                        color: number.heat === 4 ? "#ffffff" : number.heat > 0 ? root.ui.text : root.ui.dim
                        text: root.monitor.cell(row.item, number.column)
                    }
                }
            }
        }
    }
}
