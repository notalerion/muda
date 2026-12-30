// SPDX-License-Identifier: GPL-3.0-or-later
// Log of one service: search, follow, copy
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../kit" as Kit

Item {
    id: root

    property var ui: null
    property bool follow: true
    readonly property var model: ui.model
    readonly property var lines: model.shownLog
    signal menuAsked(line: var, item: var, x: real, y: real)

    function toEnd(): void {
        if (root.follow)
            list.positionViewAtEnd();
    }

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
    activeFocusOnTab: true
    Accessible.role: Accessible.List
    Accessible.name: model.tr("Log")
    Keys.onUpPressed: { root.follow = false; list.flick(0, 600); }
    Keys.onDownPressed: list.flick(0, -600)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_End)
            root.follow = true;
        else if (event.key === Qt.Key_Home) {
            root.follow = false;
            list.positionViewAtBeginning();
        } else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            root.follow = false;
            list.contentY = Math.max(list.originY, Math.min(list.originY + list.contentHeight - list.height, list.contentY + (event.key === Qt.Key_PageUp ? -1 : 1) * list.height * 0.9));
        } else
            return;
        event.accepted = true;
    }

    ListModel {
        id: rows
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: rows
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }
        // Scrolling up lets go of the end, scrolling back to it holds on again
        onMovementEnded: root.follow = atYEnd
        onHeightChanged: Qt.callLater(root.toEnd)
        onContentHeightChanged: if (root.follow) Qt.callLater(root.toEnd)

        delegate: Rectangle {
            id: row

            required property int index
            readonly property var line: root.lines[index] ?? ({ time: 0, level: "info", text: "" })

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
        visible: root.lines.length === 0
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
            text: root.model.logError || (root.model.logLoading ? root.model.tr("Reading the log...") : root.model.logQuery ? root.model.tr("No line has \"%1\" in it.").arg(root.model.logQuery) : root.model.tr("This service has not written anything yet."))
        }
    }
}
