// SPDX-License-Identifier: GPL-3.0-or-later
// Log of one service: search, follow, copy
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import ".." as Base
import "../kit" as Kit

Item {
    id: root

    property var ui: null
    property alias follow: list.follow
    readonly property var model: ui.model
    signal menuAsked(line: var, item: var, x: real, y: real)

    activeFocusOnTab: true
    Accessible.role: Accessible.List
    Accessible.name: model.tr("Log")
    Keys.onPressed: event => event.accepted = list.press(event.key)

    Base.LogView {
        id: list

        anchors.fill: parent
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        lines: root.model.shownLog
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }

        delegate: Rectangle {
            id: row

            required property int index
            readonly property var line: list.lineAt(index)

            width: list.width
            height: Math.max(20, words.height + 4)
            color: line.level === "error" ? root.ui.badBack : line.level === "warning" ? root.ui.warnBack : lineMouse.containsMouse ? root.ui.hover : "transparent"
            Accessible.role: Accessible.ListItem
            Accessible.name: `${stamp.text} ${line.text}`

            Kit.Words {
                id: stamp

                x: 16
                y: 2
                width: 116
                ui: root.ui
                color: root.ui.dim
                font.family: root.ui.look.monoFont
                text: root.model.logTime(row.line)
            }

            Glyph {
                visible: row.line.level !== "info"
                x: 134
                y: 4
                ui: root.ui
                size: 12
                name: row.line.level === "error" ? "failed" : "warning"
                color: row.line.level === "error" ? root.ui.bad : root.ui.warn
            }

            Kit.Words {
                id: words

                x: 156
                y: 2
                width: parent.width - x - 20
                ui: root.ui
                wrapMode: Text.Wrap
                font.family: root.ui.look.monoFont
                text: row.line.text
            }

            MouseArea {
                id: lineMouse

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.RightButton
                onClicked: mouse => root.menuAsked(row.line, row, mouse.x, mouse.y)
            }
        }
    }

    Column {
        anchors.centerIn: parent
        visible: list.count === 0
        width: Math.min(420, parent.width - 48)
        spacing: 8

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            ui: root.ui
            size: 32
            name: root.model.logError ? "warning" : "log"
            color: root.ui.off
        }

        Kit.Words {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            ui: root.ui
            size: 14
            color: root.ui.dim
            text: root.model.logEmpty
        }
    }
}
