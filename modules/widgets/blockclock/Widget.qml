// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Column {
    id: root

    property var w

    Now {
        id: now

        live: root.w.live
    }

    Ink {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        face: "pixel"
        px: 96
        style: Text.Raised
        styleColor: "#80000000"
        tone: root.w.settings.tone ?? "white"
        text: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm AP" : "HH:mm")
    }
    Ink {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        face: "pixel"
        px: 24
        tone: root.w.settings.tone ?? "white"
        text: root.w.locale.toString(now.date, "dddd, d MMMM yyyy")
    }
}
