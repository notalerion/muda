// SPDX-License-Identifier: GPL-3.0-or-later
// A gate of brass with a stone in it, the time in brass on both sides (kit/shaders/hex-clock.frag). Its golden ring is a clock by
// itself: gold for the minutes, a spark for the seconds, a burning rune for the hour. The stone and the plate tell of sun and moon
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string time: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm ap" : "HH:mm").split(" ")[0].padStart(5, " ")

    // Times of the day go from 0 to 1. From "7:54" or "7:54 AM"; not a number while the place is not known
    function part(text: string): real {
        const m = /(\d+):(\d+)\s*([AP])?/i.exec(text);
        return m ? ((m[3] ? Number(m[1]) % 12 + (m[3].toUpperCase() === "P" ? 12 : 0) : Number(m[1])) + Number(m[2]) / 60) / 24 : NaN;
    }
    readonly property real today: (now.date.getHours() + now.date.getMinutes() / 60) / 24
    readonly property real rise: root.part(root.w.services.weather?.sunrise ?? "")
    readonly property real fall: root.part(root.w.services.weather?.sunset ?? "")
    readonly property bool known: root.rise < root.fall
    // Above 0 the sun is down, at 1 for 40 minutes. The light in the stone goes by it; from 7 to 19 while the place is not known.
    // Both as for the wallpapers that follow the sun
    readonly property real down: Math.max((root.known ? root.rise : 7 / 24) - root.today, root.today - (root.known ? root.fall : 19 / 24)) * 36
    // Age of the moon, 0 new, 0.5 full, right to half an hour or so (Meeus, Astronomical Algorithms, chapter 48)
    readonly property real moon: {
        const t = (now.date.getTime() / 86400000 - 10957.5) / 36525, s = x => Math.sin(x * Math.PI / 180);
        const d = 297.850 + 445267.1114 * t, sun = 357.529 + 35999.0503 * t, own = 134.963 + 477198.8675 * t;
        return (d + 6.289 * s(own) - 2.100 * s(sun) + 1.274 * s(2 * d - own) + 0.658 * s(2 * d) + 0.214 * s(2 * own) + 0.110 * s(d)) / 360 % 1;
    }

    // What the plate says: how long to sunrise or sunset, and click by click the hours of both, the moon, the date
    property int page: 0
    readonly property bool moonlit: root.page === (root.known ? 2 : 1) // while it speaks of the moon the stone shows it
    readonly property var pages: {
        const tr = root.w.tr, sunny = root.today >= root.rise && root.today < root.fall;
        const names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"];
        const clock = at => root.w.locale.toString(new Date(2000, 0, 1, 0, Math.round(at * 1440)), root.w.settings.twelve ? "h:mm ap" : "HH:mm");
        const left = Math.round(((sunny ? root.fall : root.rise) - root.today + 1) % 1 * 1440);
        const date = root.w.locale.toString(now.date, root.w.locale.name === "en_US" ? "dddd · MMMM d" : "dddd · d MMMM");
        const moon = `${tr(names[Math.floor(root.moon * 8 + 0.5) % 8])} · ${Math.round((1 - Math.cos(root.moon * 2 * Math.PI)) * 50)} %`;
        if (!root.known)
            return [date, moon];
        return [`${tr(sunny ? "Sunset" : "Sunrise")} · ${left < 60 ? "" : `${Math.floor(left / 60)} h `}${left % 60} min`, `${tr("Sunrise")} ${clock(root.rise)} · ${tr("Sunset")} ${clock(root.fall)}`, moon, date];
    }

    Now {
        id: now

        live: root.w.live
    }
    Forge {
        id: gate

        property real second: -7.5 // below 0 nothing goes round, the light only lies there
        property real grow: Math.min(1, gate.step / 12)
        property real flare: gate.struck ? Math.max(0, Math.min(1, (10 - gate.step) / 4)) : 0
        // From a little before the top; at first also a little further than the minute, so that the rune there is whole
        property vector2d gold: {
            const to = minute => minute / 60 + 0.036 * Math.max(0, 1 - minute / 9);
            if (gate.struck && gate.step < 16)
                return Qt.vector2d([0.02, 0.1, 0.22, 0.37, 0.53, 0.69, 0.83, 0.93][gate.step - 8] ?? -0.034, 1.04);
            return Qt.vector2d(-0.034, to(now.date.getMinutes() - 1 + Math.min(1, gate.step / 5)));
        }
        property real night: root.moonlit ? 1 : Math.max(0, Math.min(1, root.down))
        property real red: root.moonlit ? 0 : Math.max(0, 1 - Math.abs(root.down))
        property real moon: root.moon
        property vector4d fresh: Qt.vector4d(0, 0, 0, 0)
        // Each minute the new numerals are drawn first and painted then, and the gold goes on. Each hour all runes burn, the ring
        // turns by a notch and the gold is taken off. step: how many drawings ago it began
        property int step: 99
        property bool struck: false
        property string old // the time before; as text, for a vector kept in a variable goes on following its property

        onDigitsChanged: {
            const a = gate.old, b = root.time, of = i => a[i] === b[i] ? 0 : 1;
            gate.old = b;
            if (!a || !gate.moves)
                return;
            gate.fresh = Qt.vector4d(of(0), of(1), of(3), of(4));
            gate.struck = a.endsWith("59") && b.endsWith("00");
            gate.more = gate.struck ? 17 : 12;
            gate.step = 0;
        }

        // The spark is set with each drawing, so it needs no timer; the next drawing comes with the next second
        function look(): void {
            const ms = Date.now() % 60000;
            gate.second = Math.floor(ms / 1000);
            gate.pace = 1020 - ms % 1000;
        }
        onTimeChanged: gate.look()
        onMoreChanged: {
            gate.step++;
            gate.look();
        }
        onMovesChanged: {
            if (gate.moves)
                return;
            gate.second = -7.5;
            gate.step = 99;
        }

        anchors.fill: parent
        w: root.w
        kind: "clock"
        pace: 1000
        hour: now.date.getHours() % 12 + (gate.struck ? [-1, -1.07, -0.78, -0.32, 0.07, -0.03][gate.step] ?? 0 : 0)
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
        text: (root.pages[root.page] ?? root.pages[0]).toUpperCase()

        FontLoader {
            id: letters

            source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
        }
    }
    // The gate and the plate under it
    MouseArea {
        x: 210
        y: 12
        width: 200
        height: 235
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.page = (root.page + 1) % root.pages.length;
            back.restart();
        }

        Timer {
            id: back

            interval: 12000
            onTriggered: root.page = 0
        }
    }
}
