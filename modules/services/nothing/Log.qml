// SPDX-License-Identifier: GPL-3.0-or-later
// Log of one service over the whole window
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import ".." as Base
import "parts" as Parts

Rectangle {
    id: root

    property var ui: null
    property alias follow: list.follow
    readonly property var model: ui.model
    readonly property bool wide: width >= 760

    function search(): void {
        field.focusInput();
    }

    color: ui.base
    Keys.onPressed: event => event.accepted = list.press(event.key)

    MouseArea { // Nothing below it answers
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Row {
        id: title

        x: 24
        y: 20
        spacing: 16

        Parts.Key {
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            text: root.model.tr("Back")
            onClicked: root.model.closeLog()
        }

        Parts.Digits {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.width - 140 - (root.wide ? 440 : 0))
            ui: root.ui
            size: 24
            elide: Text.ElideRight
            font.capitalization: Font.AllUppercase
            text: root.model.serviceById[root.model.logId]?.name ?? root.model.logId
        }
    }

    Row {
        id: tools

        x: root.wide ? parent.width - width - 24 : 24
        y: root.wide ? 20 : 64
        spacing: 8

        Parts.Field {
            id: field

            width: root.wide ? 200 : Math.max(120, root.width - 48 - 190)
            ui: root.ui
            placeholder: root.model.tr("Search the log")
            Accessible.role: Accessible.EditableText
            Accessible.name: placeholder
            onEdited: value => root.model.logQuery = value
            onAccepted: list.forceActiveFocus()

            Connections {
                target: root.model

                function onLogIdChanged(): void {
                    field.text = "";
                    root.follow = true;
                }
            }
        }

        Parts.Key {
            ui: root.ui
            current: root.follow
            text: root.model.tr("Follow")
            onClicked: root.follow = !root.follow
        }

        Parts.Key {
            ui: root.ui
            enabled: list.count > 0
            text: root.model.tr("Copy")
            onClicked: root.model.copyLog()
        }
    }

    Rectangle {
        id: rule

        x: 24
        y: tools.y + 48
        width: parent.width - 48
        height: 1
        color: root.ui.line
    }

    Base.LogView {
        id: list

        x: 24
        anchors.top: rule.bottom
        anchors.topMargin: 8
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: parent.width - 36
        lines: root.model.shownLog
        activeFocusOnTab: true
        ScrollBar.vertical: Parts.Bar {
            ui: root.ui
        }
        Accessible.role: Accessible.List
        Accessible.name: root.model.tr("Log")

        delegate: Item {
            id: row

            required property int index
            readonly property var line: list.lineAt(index)
            readonly property int inset: root.wide ? 150 : 92

            width: list.width - 16
            height: words.height + 6
            Accessible.role: Accessible.ListItem
            Accessible.name: `${stamp.text} ${line.text}`

            Parts.Words {
                id: stamp

                y: 3
                width: row.inset - 24
                ui: root.ui
                size: 12
                mono: true
                color: root.ui.dim
                text: root.model.logTime(row.line)
            }

            Rectangle {
                visible: row.line.level !== "info"
                x: row.inset - 16
                y: 8
                width: 7
                height: 7
                radius: 3.5
                color: row.line.level === "error" ? root.ui.red : "transparent"
                border.width: row.line.level === "error" ? 0 : 1
                border.color: root.ui.text
            }

            Parts.Words {
                id: words

                x: row.inset
                y: 3
                width: parent.width - x
                ui: root.ui
                size: 12
                mono: true
                wrapMode: Text.Wrap
                color: row.line.level === "info" ? root.ui.soft : root.ui.text
                text: row.line.text
            }
        }
    }

    Parts.Words {
        anchors.centerIn: list
        visible: list.count === 0
        width: Math.min(420, parent.width - 48)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        ui: root.ui
        color: root.ui.dim
        text: root.model.logEmpty
    }
}
