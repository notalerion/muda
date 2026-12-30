// SPDX-License-Identifier: GPL-3.0-or-later
// Plain list with columns, for startup apps and services
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    property var ui: null
    property var columns: []       // { title, width }; the first may hold an icon
    property var rows: []          // { key, icon, cells: [] }
    property string selected: ""
    property string empty: ""
    property int sortBy: 0
    property bool descending: false
    readonly property var sorted: {
        const sign = root.descending ? -1 : 1, by = root.sortBy;
        return [...root.rows].sort((a, b) => sign * String(a.cells[by]).localeCompare(String(b.cells[by])) || String(a.cells[0]).localeCompare(String(b.cells[0])));
    }
    signal picked(key: string)
    signal used(key: string)

    Item {
        id: head

        width: parent.width
        height: 35

        Row {
            Repeater {
                model: root.columns

                Rectangle {
                    id: title

                    required property var modelData
                    required property int index

                    width: modelData.width
                    height: 34
                    color: headMouse.containsMouse ? root.ui.hover : "transparent"

                    Icon {
                        visible: root.sortBy === title.index
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 2
                        size: 10
                        name: root.descending ? "chevron-down" : "chevron-up"
                        color: root.ui.dim
                    }

                    Words {
                        x: title.index ? 7 : 16
                        y: 14
                        ui: root.ui
                        color: root.ui.dim
                        text: title.modelData.title
                    }

                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: root.ui.line
                    }

                    MouseArea {
                        id: headMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.descending = root.sortBy === title.index && !root.descending;
                            root.sortBy = title.index;
                        }
                    }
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

        anchors.top: head.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: root.sorted.length
        ScrollBar.vertical: Bar {
            ui: root.ui
        }

        delegate: Rectangle {
            id: row

            required property int index
            readonly property var item: root.sorted[index] ?? ({ key: "", icon: "", cells: [] })

            width: list.width
            height: 28
            color: item.key === root.selected ? (root.ui.dark ? "#2f3b46" : "#dfe8f5") : rowMouse.containsMouse ? root.ui.hover : "transparent"

            Image {
                visible: row.item.icon !== undefined
                x: 36
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                sourceSize: Qt.size(48, 48)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.icon ?? ""
            }

            Row {
                Repeater {
                    model: root.columns.length

                    Item {
                        id: cell

                        required property int index
                        readonly property int inset: index ? 7 : row.item.icon !== undefined ? 58 : 16

                        width: root.columns[index].width
                        height: row.height

                        Words {
                            x: cell.inset
                            width: parent.width - x - 6
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            text: row.item.cells[cell.index] ?? ""
                        }

                        Rectangle {
                            anchors.right: parent.right
                            width: 1
                            height: parent.height
                            color: root.ui.line
                        }
                    }
                }
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.picked(row.item.key)
                onDoubleClicked: root.used(row.item.key)
            }
        }
    }

    Words {
        anchors.centerIn: list
        visible: list.count === 0
        ui: root.ui
        size: 14
        color: root.ui?.dim ?? "white"
        text: root.empty
    }
}
