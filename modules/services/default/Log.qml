// SPDX-License-Identifier: GPL-3.0-or-later
// The log of one service, over the list. Stays at the end until it is scrolled up.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell

FocusScope {
    id: root

    property var model: null
    property var look: null
    property bool atEnd: true

    function toEnd(): void {
        root.atEnd = true;
        lines.positionViewAtEnd();
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.model.closeLog();
        else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier)
            search.take();
        else if (event.key === Qt.Key_End)
            root.toEnd();
        else if (event.key === Qt.Key_Home) {
            root.atEnd = false;
            lines.positionViewAtBeginning();
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) {
            root.atEnd = false;
            lines.contentY = Math.max(lines.originY, lines.contentY - (event.key === Qt.Key_Up ? 40 : lines.height));
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) {
            lines.contentY = Math.max(lines.originY, Math.min(lines.originY + lines.contentHeight - lines.height, lines.contentY + (event.key === Qt.Key_Down ? 40 : lines.height)));
            root.atEnd = lines.atYEnd;
        } else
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

        ListView {
            id: lines

            anchors.fill: parent
            anchors.margins: 14
            clip: true
            model: ScriptModel {
                values: root.model.shownLog
            }
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            onMovementEnded: root.atEnd = atYEnd
            onCountChanged: if (root.atEnd) Qt.callLater(positionViewAtEnd)
            onHeightChanged: if (root.atEnd) Qt.callLater(positionViewAtEnd)

            delegate: Row {
                id: line

                required property var modelData

                width: ListView.view.width - 12
                spacing: 12

                Words {
                    id: when

                    topPadding: 3
                    look: root.look
                    color: root.look.off
                    font.family: root.look.monoFont
                    font.pixelSize: 12
                    text: root.model.logTime(line.modelData)
                }

                TextEdit {
                    topPadding: 3
                    width: line.width - when.width - 12
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                    color: line.modelData.level === "error" ? root.look.bad : line.modelData.level === "warning" ? root.look.tone("tertiary", "#d0bfe8", "#655a7c") : root.look.text
                    selectionColor: root.look.accentColor
                    selectedTextColor: root.look.accentInk
                    font.family: root.look.monoFont
                    font.pixelSize: 12
                    text: line.modelData.text
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }

            ScrollBar.vertical: Scroller {
                look: root.look
                onPressedChanged: if (!pressed) root.atEnd = lines.atYEnd
            }
        }

        Empty {
            anchors.fill: parent
            visible: root.model.shownLog.length === 0
            look: root.look
            icon: root.model.logLoading ? "hourglass_top" : root.model.logError ? "lock" : root.model.logQuery ? "search_off" : "article"
            text: root.model.logLoading ? root.model.tr("Reading the log") : root.model.logError || (root.model.logQuery ? root.model.tr("No line has these words") : root.model.tr("Nothing in the log yet"))
        }

        Press {
            visible: !root.atEnd && root.model.shownLog.length > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            look: root.look
            filled: true
            icon: "arrow_downward"
            text: root.model.tr("Newest")
            onClicked: root.toEnd()
        }
    }

    // The wheel does not count as a movement
    WheelHandler {
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.atEnd = false;
            else
                Qt.callLater(() => root.atEnd = lines.atYEnd);
        }
        blocking: false
        target: null
    }
}
