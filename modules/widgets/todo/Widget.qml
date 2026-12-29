// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var list: root.w.store.list ?? []
    readonly property var shown: [...root.list.filter(t => !t.done), ...root.list.filter(t => t.done)]
    readonly property int open: root.list.filter(t => !t.done).length

    function put(list: var): void {
        root.w.save({ list });
    }

    Field {
        id: field

        width: parent.width
        hint: root.w.tr("Add a task")
        onAccepted: text => {
            if (text.trim() !== "" && !root.w.trial)
                root.put([{ id: Date.now().toString(36), text: text.trim(), done: false }, ...root.list]);
            field.text = "";
        }
    }

    Rows {
        anchors.fill: parent
        anchors.topMargin: 36
        anchors.bottomMargin: root.w.small ? 0 : 24
        spacing: 0
        model: root.shown

        delegate: Tile {
            id: line

            required property var modelData

            width: ListView.view.width
            height: 32
            button: true
            plain: true
            onClicked: root.put(root.list.map(t => t.id === line.modelData.id ? Object.assign({}, t, { done: !t.done }) : t))

            Tick {
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                on: line.modelData.done
                onClicked: line.clicked()
            }
            Txt {
                x: 34
                width: parent.width - 64
                height: parent.height
                sub: line.modelData.done
                font.strikeout: line.modelData.done
                text: line.modelData.text
            }
            Btn {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                iconSize: 12
                hint: root.w.tr("Delete")
                onClicked: root.put(root.list.filter(t => t.id !== line.modelData.id))
            }
        }
    }

    Txt {
        anchors.bottom: parent.bottom
        visible: !root.w.small
        sub: true
        text: root.open === 0 ? root.w.tr("Nothing left to do") : root.w.tr("%1 open").arg(root.open)
    }

    Btn {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -6
        visible: !root.w.small && root.open < root.list.length
        flat: true
        text: root.w.tr("Clear done")
        onClicked: root.put(root.list.filter(t => !t.done))
    }
}
