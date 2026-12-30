// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Processes.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts"

Item {
    id: root

    property var ui: null
    readonly property var look: ui?.look ?? null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var columns: monitor?.columns ?? []
    readonly property int cell: Math.max(74, Math.min(104, Math.floor((width - 240) / Math.max(1, columns.length))))
    readonly property int nameWidth: head.width - columns.length * cell

    Item {
        id: head

        x: 16
        width: parent.width - 40
        height: 68

        Head {
            width: root.nameWidth
            by: "name"
            title: root.monitor?.tr("Name") ?? ""
        }

        Repeater {
            model: root.columns.length

            Head {
                required property int index
                readonly property var column: root.columns[index] ?? ({ id: "", title: "", total: "" })

                x: root.nameWidth + index * root.cell
                width: root.cell
                number: true
                by: column.id
                title: column.title
                total: column.total
            }
        }
    }

    component Head: Rectangle {
        id: top

        property string by: ""
        property string title: ""
        property string total: ""
        property bool number: false
        readonly property bool sorted: root.monitor?.sortBy === by

        y: 8
        height: 56
        radius: 16
        color: Qt.alpha(root.look?.text ?? "white", topMouse.containsMouse ? 0.08 : 0)
        border.width: activeFocus ? 2 : 0
        border.color: root.look?.accentColor ?? "white"
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: `${title} ${total}`
        Keys.onReturnPressed: root.monitor.sort(by)
        Keys.onSpacePressed: root.monitor.sort(by)

        Words {
            x: 12
            y: 6
            width: parent.width - 24
            horizontalAlignment: Text.AlignRight
            look: root.look
            font.pixelSize: 20
            color: parseInt(top.total) >= 90 ? root.look.bad : root.look?.text ?? "white"
            text: top.total
        }

        Row {
            x: top.number ? parent.width - width - 12 : 12
            y: 33
            spacing: 2

            Symbol {
                visible: top.sorted
                size: 16
                color: root.look?.accentColor ?? "white"
                text: root.monitor?.descending ? "arrow_downward" : "arrow_upward"
            }

            Words {
                look: root.look
                strong: top.sorted
                font.pixelSize: 13
                color: top.sorted ? root.look.accentColor : root.look?.dim ?? "white"
                text: top.title
            }
        }

        MouseArea {
            id: topMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.monitor.sort(top.by)
        }
    }

    ListView {
        id: list

        x: 16
        y: head.height + 4
        width: parent.width - 24
        height: parent.height - y - 12
        clip: true
        spacing: 2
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
        ScrollBar.vertical: Scroller {
            look: root.look
        }

        Connections {
            target: root.monitor

            function onSelectedChanged(): void {
                const at = root.monitor.rows.findIndex(r => r.key === root.monitor.selected);
                if (at >= 0)
                    list.positionViewAtIndex(at, ListView.Contain);
            }
        }

        delegate: Item {
            id: row

            required property int index
            readonly property var none: ({ type: "head", key: "", label: "" })
            readonly property var item: root.monitor?.rows[index] ?? none
            readonly property bool title: item.type === "head"
            readonly property bool numbers: item.type === "task" || item.type === "part"
            readonly property bool current: !title && root.monitor.selected === item.key
            readonly property bool first: index === 0 || root.monitor?.rows[index - 1]?.type === "head"
            readonly property bool last: (root.monitor?.rows[index + 1] ?? none).type === "head"
            readonly property color ink: current ? root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : root.look.text

            width: head.width
            height: 40

            Rectangle {
                anchors.fill: parent
                visible: !row.title
                topLeftRadius: row.current ? 20 : row.first ? 16 : 4
                topRightRadius: topLeftRadius
                bottomLeftRadius: row.current ? 20 : row.last ? 16 : 4
                bottomRightRadius: bottomLeftRadius
                color: Qt.tint(row.current ? root.look.tone("secondaryContainer", "#384956", "#d3e5f5") : root.look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(row.ink, rowMouse.containsMouse && !row.current ? 0.08 : 0))
            }

            Words {
                visible: row.title
                x: 12
                y: 14
                look: root.look
                strong: true
                color: root.look.dim
                text: row.item.label
            }

            Image {
                visible: row.item.type === "task"
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                sourceSize: Qt.size(48, 48)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.type === "task" ? row.item.icon : ""
            }

            Symbol {
                visible: row.item.type === "task" && !row.item.icon
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                size: 24
                color: row.current ? row.ink : root.look.dim
                text: "deployed_code"
            }

            Words {
                visible: !row.title
                x: row.item.type === "task" ? 48 : 64
                width: root.nameWidth - x - 36
                anchors.verticalCenter: parent.verticalCenter
                look: root.look
                color: row.item.type === "task" ? row.ink : row.current ? row.ink : root.look.dim
                text: row.item.type === "task" && row.item.count > 1 ? `${row.item.label} (${row.item.count})` : row.item.label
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

            Press {
                visible: row.item.canOpen === true
                x: root.nameWidth - 34
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                activeFocusOnTab: false
                look: root.look
                icon: row.item.open ? "expand_less" : "expand_more"
                says: root.monitor.tr("Show its processes")
                onClicked: root.monitor.toggle(row.item.key)
            }

            Repeater {
                model: row.numbers ? root.columns.length : 0

                Rectangle {
                    id: number

                    required property int index
                    readonly property string column: root.columns[index]?.id ?? "cpu"
                    readonly property int heat: root.monitor.heat(row.item, column)

                    x: root.nameWidth + index * root.cell + 2
                    y: 6
                    width: root.cell - 4
                    height: 28
                    radius: 14
                    color: heat === 4 ? root.look.accentColor : Qt.alpha(root.look.accentColor, [0, 0.1, 0.2, 0.32][heat])

                    Words {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        look: root.look
                        font.pixelSize: 13
                        color: number.heat === 4 ? root.look.accentInk : number.heat > 0 || row.current ? row.ink : root.look.dim
                        text: root.monitor.cell(row.item, number.column)
                    }
                }
            }
        }
    }

    Words {
        anchors.centerIn: list
        visible: (root.monitor?.rows.length ?? 0) === 0
        look: root.look
        color: root.look?.dim ?? "white"
        text: root.monitor?.filter ? root.monitor.tr("Nothing found") : root.monitor?.tr("One moment...") ?? ""
    }
}
