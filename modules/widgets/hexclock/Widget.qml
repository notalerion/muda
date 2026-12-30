// SPDX-License-Identifier: GPL-3.0-or-later
// A gate of brass, the time in brass on both sides (kit/shaders/hex-clock.frag). The ring is painted while the hour goes on;
// inside it the day with its sun, and the moon as it is tonight. A click on the gate tells about them
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string time: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm ap" : "HH:mm").split(" ")[0].padStart(5, " ")

    // From "7:54" or "7:54 AM"; the hour given where the place is not known
    function part(text: string, hour: real): real {
        const m = /(\d+):(\d+)\s*([AP])?/i.exec(text ?? "");
        return m ? ((m[3] ? Number(m[1]) % 12 + (m[3].toUpperCase() === "P" ? 12 : 0) : Number(m[1])) + Number(m[2]) / 60) / 24 : hour / 24;
    }
    readonly property var weather: root.w.services.weather
    readonly property real today: (now.date.getHours() + now.date.getMinutes() / 60) / 24
    readonly property real rise: root.part(root.weather?.sunrise, 7)
    readonly property real fall: root.part(root.weather?.sunset, 19)
    // Since the new moon of 6 January 2000, in moons
    readonly property real moon: ((now.date.getTime() - 947182440000) / 86400000 / 29.530588853) % 1
    readonly property var pages: {
        const tr = root.w.tr;
        const left = to => {
            const m = Math.round(((to - root.today + 1) % 1) * 1440);
            return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`;
        };
        const sunny = root.today >= root.rise && root.today < root.fall;
        const names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"];
        const clock = at => root.w.locale.toString(new Date(2000, 0, 1, 0, Math.round(at * 1440)), root.w.settings.twelve ? "h:mm ap" : "HH:mm");
        return [root.w.locale.toString(now.date, "dddd · d MMMM"), `${tr("Sunrise")} ${clock(root.rise)} · ${tr("Sunset")} ${clock(root.fall)}`, `${tr(sunny ? "Sunset" : "Sunrise")} · ${left(sunny ? root.fall : root.rise)}`, `${tr(names[Math.floor(root.moon * 8 + 0.5) % 8])} · ${Math.round((1 - Math.cos(root.moon * 6.2831853)) * 50)} %`];
    }

    Now {
        id: now

        live: root.w.live
    }
    Forge {
        id: gate

        property vector4d fresh: Qt.vector4d(0, 0, 0, 0)
        property vector4d old: gate.digits
        property vector4d sky: Qt.vector4d(root.today, root.rise, root.fall, root.moon)
        property int page: 0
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
        text: root.pages[gate.page].toUpperCase()

        FontLoader {
            id: letters

            source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
        }
    }
    // A touch of the gate: sun, what is left of the day or the night, moon; then the date again
    MouseArea {
        x: 210
        y: 12
        width: 200
        height: 200
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            gate.page = (gate.page + 1) % root.pages.length;
            back.restart();
        }

        Timer {
            id: back

            interval: 12000
            onTriggered: gate.page = 0
        }
    }
}
