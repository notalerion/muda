// SPDX-License-Identifier: GPL-3.0-or-later
// A gate of brass with a stone in it, the time in brass on both sides (kit/shaders/hex-clock.frag). The ring is painted while
// the hour goes on; what is left of it is still a drawing
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string time: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm ap" : "HH:mm").split(" ")[0].padStart(5, " ")

    Now {
        id: now

        live: root.w.live
    }
    Forge {
        id: gate

        property vector4d fresh: Qt.vector4d(0, 0, 0, 0)
        property vector4d old: gate.digits
        property real grow: 1 // painted in 12 drawings, each held

        // A new numeral is first drawn, then painted
        onDigitsChanged: {
            const a = gate.old, b = gate.digits;
            gate.old = b;
            if (!a || !gate.moves)
                return;
            gate.fresh = Qt.vector4d(a.x !== b.x ? 1 : 0, a.y !== b.y ? 1 : 0, a.z !== b.z ? 1 : 0, a.w !== b.w ? 1 : 0);
            gate.grow = 0;
        }

        Timer {
            running: gate.grow < 1
            repeat: true
            interval: 90
            onTriggered: gate.grow = Math.min(1, gate.grow + 0.083)
        }

        anchors.fill: parent
        w: root.w
        kind: "clock"
        hour: now.date.getHours() % 12
        minute: now.date.getMinutes() / 60
        digits: {
            const of = i => root.time[i] === " " ? -1 : Number(root.time[i]);
            return Qt.vector4d(of(0), of(1), of(3), of(4));
        }
    }
    Ink {
        x: 160
        y: 214
        width: 300
        height: 26
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: 19, letterSpacing: 2.5 })
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 11
        tone: "#f6e2ae"
        style: Text.Raised
        styleColor: "#050a18"
        text: root.w.locale.toString(now.date, "dddd · d MMMM").toUpperCase()

        FontLoader {
            id: letters

            source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
        }
    }
}
