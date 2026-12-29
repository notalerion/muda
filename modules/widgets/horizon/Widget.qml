// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Column {
    id: root

    property var w
    readonly property string tone: root.w.settings.tone ?? "white"

    spacing: 14

    Now {
        id: now

        live: root.w.live
    }

    Ink {
        width: parent.width
        height: 96
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        fontSizeMode: Text.Fit
        minimumPixelSize: 30
        px: 84
        tone: root.tone
        text: root.w.locale.toString(now.date, "dddd").toUpperCase()
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 120
        height: 2
        color: line.color
    }

    Ink {
        id: line

        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        strong: false
        px: 20
        tone: root.tone
        text: `${root.w.locale.toString(now.date, "d MMMM yyyy").toUpperCase()}   -  ${Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm AP" : "HH:mm")}  -`
    }
}
