// SPDX-License-Identifier: GPL-3.0-or-later
// The log of one service, over the list. Stays at the end until it is scrolled up.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import ".." as Base

FocusScope {
    id: root

    property var model: null
    property var look: null

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.model.closeLog();
        else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier)
            search.take();
        else if (!lines.press(event.key))
            return;
        event.accepted = true;
    }

    Row {
        id: bar

        x: 20
        y: 16
        width: parent.width - 40
        height: 48
        spacing: 12

        Press {
            id: back

            anchors.verticalCenter: parent.verticalCenter
            focus: true
            look: root.look
            tonal: true
            icon: "arrow_back"
            says: root.model.tr("Back to the list")
            onClicked: root.model.closeLog()
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(80, parent.width - back.width - search.width - copy.width - 36)

            Words {
                width: parent.width
                look: root.look
                font.pixelSize: 20
                text: root.model.serviceById[root.model.logId]?.name ?? ""
                Accessible.role: Accessible.Heading
            }

            Words {
                width: parent.width
                look: root.look
                color: root.look.dim
                font.pixelSize: 12
                text: root.model.logQuery ? root.model.tr("%1 of %2 lines").arg(root.model.shownLog.length).arg(root.model.logLines.length) : root.model.tr("Log, new lines appear by themselves")
            }
        }

        Search {
            id: search

            width: Math.min(280, bar.width * 0.4)
            look: root.look
            hint: root.model.tr("Search the log")
            text: root.model.logQuery
            onEdited: value => {
                root.model.logQuery = value;
                text = Qt.binding(() => root.model.logQuery);
            }
            onLeave: back.forceActiveFocus()
        }

        Press {
            id: copy

            anchors.verticalCenter: parent.verticalCenter
            enabled: root.model.shownLog.length > 0
            look: root.look
            tonal: true
            icon: "content_copy"
            says: root.model.tr("Copy the lines")
            onClicked: root.model.copyLog()
        }
    }

    Rectangle {
        id: sheet

        x: 20
        y: 80
        width: parent.width - 40
        height: parent.height - y - 20
        radius: 24
        color: root.look.tone("surfaceContainer", "#1c2024", "#ecedf6")

        Base.LogView {
            id: lines

            anchors.fill: parent
            anchors.margins: 14
            lines: root.model.shownLog

            delegate: Row {
                id: line

                required property int index
                readonly property var entry: lines.lineAt(index)

                width: ListView.view.width - 12
                spacing: 12

                Words {
                    id: when

                    topPadding: 3
                    look: root.look
                    color: root.look.off
                    font.family: root.look.monoFont
                    font.pixelSize: 12
                    text: root.model.logTime(line.entry)
                }

                TextEdit {
                    topPadding: 3
                    width: line.width - when.width - 12
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                    color: line.entry.level === "error" ? root.look.bad : line.entry.level === "warning" ? root.look.tone("tertiary", "#d0bfe8", "#655a7c") : root.look.text
                    selectionColor: root.look.accentColor
                    selectedTextColor: root.look.accentInk
                    font.family: root.look.monoFont
                    font.pixelSize: 12
                    text: line.entry.text
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }

            ScrollBar.vertical: Scroller {
                look: root.look
                onPressedChanged: if (!pressed) lines.follow = lines.atYEnd
            }
        }

        Empty {
            anchors.fill: parent
            visible: root.model.shownLog.length === 0
            look: root.look
            icon: root.model.logLoading ? "hourglass_top" : root.model.logError ? "lock" : root.model.logQuery ? "search_off" : "article"
            text: root.model.logEmpty
        }

        Press {
            visible: !lines.follow && root.model.shownLog.length > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            look: root.look
            filled: true
            icon: "arrow_downward"
            text: root.model.tr("Newest")
            onClicked: lines.follow = true
        }
    }

    // The wheel does not count as a movement
    WheelHandler {
        onWheel: event => {
            if (event.angleDelta.y > 0)
                lines.follow = false;
            else
                Qt.callLater(() => lines.follow = lines.atYEnd);
        }
        blocking: false
        target: null
    }
}
