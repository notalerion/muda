// SPDX-License-Identifier: GPL-3.0-or-later
// Log of one service over the whole window
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts

Rectangle {
    id: root

    property var ui: null
    property bool follow: true
    readonly property var model: ui.model
    readonly property var lines: model.shownLog
    readonly property bool wide: width >= 760

    function toEnd(): void {
        if (root.follow)
            list.positionViewAtEnd();
    }

    function search(): void {
        field.focusInput();
    }

    color: ui.base
    onFollowChanged: toEnd()
    onLinesChanged: {
        const n = root.lines.length;
        while (rows.count > n)
            rows.remove(rows.count - 1);
        const more = [];
        for (let i = rows.count; i < n; i++)
            more.push({});
        if (more.length)
            rows.append(more);
        Qt.callLater(root.toEnd);
    }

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

        Key {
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

        Key {
            ui: root.ui
            current: root.follow
            text: root.model.tr("Follow")
            onClicked: root.follow = !root.follow
        }

        Key {
            ui: root.ui
            enabled: root.lines.length > 0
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

    ListModel {
        id: rows
    }

    ListView {
        id: list

        x: 24
        anchors.top: rule.bottom
        anchors.topMargin: 8
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: parent.width - 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        activeFocusOnTab: true
        model: rows
        ScrollBar.vertical: Parts.Bar {
            ui: root.ui
        }
        Accessible.role: Accessible.List
        Accessible.name: root.model.tr("Log")
        onMovementEnded: root.follow = atYEnd
        onHeightChanged: Qt.callLater(root.toEnd)
        onContentHeightChanged: if (root.follow) Qt.callLater(root.toEnd)
        Keys.onPressed: event => {
            const step = ({ [Qt.Key_Up]: -40, [Qt.Key_Down]: 40, [Qt.Key_PageUp]: -height * 0.9, [Qt.Key_PageDown]: height * 0.9, [Qt.Key_Home]: -1e9 })[event.key];
            if (event.key === Qt.Key_End)
                root.follow = true;
            else if (step !== undefined) {
                root.follow = false;
                contentY = Math.max(originY, Math.min(originY + contentHeight - height, contentY + step));
            } else
                return;
            event.accepted = true;
        }

        delegate: Item {
            id: row

            required property int index
            readonly property var line: root.lines[index] ?? ({ time: 0, level: "info", text: "" })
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
        visible: root.lines.length === 0
        width: Math.min(420, parent.width - 48)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        ui: root.ui
        color: root.ui.dim
        text: root.model.logError || (root.model.logLoading ? root.model.tr("Reading the log...") : root.model.logQuery ? root.model.tr("No line has \"%1\" in it.").arg(root.model.logQuery) : root.model.tr("This service has not written anything yet."))
    }
}
