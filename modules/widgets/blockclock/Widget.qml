// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Now {
        id: now

        live: root.w.live
    }
    Ink {
        id: tint

        visible: false
        tone: root.w.settings.tone ?? "white"
    }

    // The sun is at the top at noon
    PixArt {
        x: 83
        width: 16
        height: 16
        name: "clock"
        sourceClipRect: Qt.rect((Math.floor((now.date.getHours() * 60 + now.date.getMinutes()) / 1440 * 64) + 32) % 64 * 16, 0, 16, 16)
    }
    Pix {
        x: Math.round((root.width - width) / 2) + 1
        y: 20
        w: root.w
        n: 4
        tone: tint.color
        text: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm" : "HH:mm")
    }
    Pix {
        x: Math.round((root.width - width) / 2)
        y: 54
        w: root.w
        tone: tint.color
        text: root.w.locale.toString(now.date, root.w.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM")
    }
}
