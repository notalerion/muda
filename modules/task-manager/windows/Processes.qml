// SPDX-License-Identifier: GPL-3.0-or-later
// Name, status and the tinted numbers. Rows 28 px, headers of groups 40, head 52
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var columns: monitor?.columns ?? []
    readonly property int cell: 74
    readonly property int statusWidth: root.width < 640 ? 0 : 120
    // The numbers stay visible in a narrow window; the name gives way
    readonly property int nameWidth: Math.max(120, Math.min(Math.max(235, Math.round(root.width * 0.38)), root.width - statusWidth - columns.length * cell - 16))

    Item {
        id: head

        width: parent.width
        height: 53

        component HeadCell: Rectangle {
            id: headCell

            property string column: ""
            property string title: ""
            property string total: ""
            property bool atRight: true

            height: 52
            color: column && (headMouse.containsMouse || root.monitor?.sortBy === column && column !== "name") ? root.ui.hover : "transparent"

            Icon {
                visible: root.monitor?.sortBy === headCell.column
                anchors.horizontalCenter: parent.horizontalCenter
                y: 4
                size: 10
                name: root.monitor?.descending ? "chevron-down" : "chevron-up"
                color: root.ui?.dim ?? "white"
            }

            Words {
                anchors.right: parent.right
                anchors.rightMargin: 7
                y: 9
                ui: root.ui
                size: 15
                text: headCell.total
            }

            Words {
                x: headCell.atRight ? headCell.width - width - 7 : headCell.column === "name" ? 16 : 7
                y: 32
                ui: root.ui
                color: root.ui?.dim ?? "white"
                text: headCell.title
            }

            Rectangle {
                anchors.right: parent.right
                width: 1
                height: parent.height
                color: root.ui?.line ?? "transparent"
            }

            MouseArea {
                id: headMouse

                anchors.fill: parent
                hoverEnabled: true
                enabled: headCell.column !== ""
                onClicked: root.monitor.sort(headCell.column)
            }
        }

        Row {
            HeadCell {
                width: root.nameWidth
                column: "name"
                title: root.monitor?.tr("Name") ?? ""
                atRight: false
            }

            HeadCell {
                visible: root.statusWidth > 0
                width: root.statusWidth
                title: root.monitor?.tr("Status") ?? ""
                atRight: false
            }

            Repeater {
                model: root.columns.length

                HeadCell {
                    required property int index

                    width: root.cell
                    column: root.columns[index]?.id ?? ""
                    title: root.columns[index]?.title ?? ""
                    total: root.columns[index]?.total ?? ""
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

            width: list.width
            height: title ? 40 : 28

            Rectangle {
                anchors.fill: parent
                visible: !row.title && (rowMouse.containsMouse || row.current)
                color: row.current ? (root.ui.dark ? "#2f3b46" : "#dfe8f5") : root.ui.hover
            }

            Words {
                visible: row.title
                x: 16
                y: 11
                ui: root.ui
                size: 16
                text: row.item.label
            }

            Item {
                visible: row.item.type === "task" && row.item.canOpen
                x: 14
                width: 20
                height: parent.height

                Icon {
                    anchors.centerIn: parent
                    size: 12
                    name: row.item.open ? "chevron-down" : "chevron-right"
                    color: root.ui.dim
                }
            }

            Image {
                visible: !row.title
                x: row.item.type === "task" ? 36 : 56
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                sourceSize: Qt.size(48, 48)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.icon ?? ""
            }

            Words {
                visible: !row.title
                x: row.item.type === "task" ? 58 : 78
                width: root.nameWidth - x - 8
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: row.item.type === "task" && row.item.count > 1 ? `${row.item.label} (${row.item.count})` : row.item.label
            }

            Words {
                visible: row.item.type === "task" && root.statusWidth > 0
                x: root.nameWidth + 7
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                color: root.ui.dim
                text: row.item.stopped ? root.monitor.tr("Suspended") : ""
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                enabled: !row.title
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: {
                    root.ui.takeKeys();
                    root.monitor.selected = row.item.key;
                }
                onClicked: event => {
                    if (event.button === Qt.RightButton) {
                        const at = rowMouse.mapToItem(root, event.x, event.y);
                        menu.popup(at.x, at.y);
                    } else if (row.item.canOpen && event.x < 36)
                        root.monitor.toggle(row.item.key);
                }
                onDoubleClicked: event => {
                    if (row.item.canOpen && event.x >= 36)
                        root.monitor.toggle(row.item.key);
                }
            }

            Rectangle {
                x: root.nameWidth - 1
                width: 1
                height: parent.height
                color: root.ui.line
            }

            Rectangle {
                visible: root.statusWidth > 0
                x: root.nameWidth + root.statusWidth - 1
                width: 1
                height: parent.height
                color: root.ui.line
            }

            Row {
                x: root.nameWidth + root.statusWidth

                Repeater {
                    model: root.columns.length

                    Rectangle {
                        id: number

                        required property int index
                        readonly property string column: root.columns[index]?.id ?? "cpu"

                        width: root.cell
                        height: row.height
                        color: row.numbers ? root.ui.heat[root.monitor.heat(row.item, column)] : "transparent"

                        Rectangle {
                            anchors.fill: parent
                            visible: row.numbers && (rowMouse.containsMouse || row.current)
                            color: root.ui.dark ? "#14ffffff" : "#0f000000"
                        }

                        Rectangle {
                            anchors.right: parent.right
                            width: 1
                            height: parent.height
                            color: row.numbers && !root.ui.dark ? "#dfe3ea" : root.ui.line
                        }

                        Words {
                            visible: row.numbers
                            anchors.right: parent.right
                            anchors.rightMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            text: row.numbers ? root.monitor.cell(row.item, number.column) : ""
                        }
                    }
                }
            }
        }
    }

    Words {
        anchors.centerIn: list
        visible: list.count === 0 && root.monitor?.filter !== ""
        ui: root.ui
        size: 14
        color: root.ui?.dim ?? "white"
        text: root.monitor?.tr("No running process matches your search.") ?? ""
    }

    TaskMenu {
        id: menu

        ui: root.ui
        entries: {
            const row = root.monitor?.selectedRow;
            if (!row)
                return [];
            const out = [];
            if (row.canOpen)
                out.push([row.open ? root.monitor.tr("Collapse") : root.monitor.tr("Expand"), () => root.monitor.toggle(row.key)]);
            out.push([root.monitor.tr("End task"), () => root.monitor.endSelected()]);
            if (row.exe)
                out.push(null, [root.monitor.tr("Open file location"), () => root.monitor.openLocation(row)]);
            return out;
        }
    }
}
