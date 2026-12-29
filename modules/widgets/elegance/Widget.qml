// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string tone: root.w.settings.tone ?? "white"

    Now {
        id: now

        live: root.w.live
    }

    Ink {
        id: day

        anchors.verticalCenter: parent.verticalCenter
        width: 200
        horizontalAlignment: Text.AlignRight
        face: "thin"
        px: 210
        elide: Text.ElideNone
        tone: root.tone
        text: Qt.formatDate(now.date, "dd")
    }

    Rectangle {
        id: line

        x: 218
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 170
        color: day.color
    }

    Column {
        x: 236
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Ink {
            width: 180
            face: "thin"
            px: 40
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 20
            tone: root.tone
            text: root.w.locale.toString(now.date, "MMMM")
        }
        Ink {
            width: 180
            face: "thin"
            px: 24
            tone: root.tone
            text: root.w.locale.toString(now.date, "dddd")
        }
        Ink {
            topPadding: 14
            face: "thin"
            px: 56
            tone: root.tone
            text: Qt.formatTime(now.date, "HH:mm")
        }
    }
}
