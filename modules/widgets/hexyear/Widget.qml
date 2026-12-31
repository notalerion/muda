// SPDX-License-Identifier: GPL-3.0-or-later
// A year on GitHub, set in stones on the drum of a music box (kit/shaders/hex-drum.frag). A click plays it, and the great stone
// burns with the tune; a right click opens the profile
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var year: null // { user, total, first, days }
    property string error: ""
    property int pointed: -1 // the day under the pointer
    readonly property var days: root.year?.days ?? []
    readonly property int most: root.days.reduce((a, b) => Math.max(a, b), 1)
    readonly property int today: root.days.length - 1
    // The weeks in which a month begins, and its name
    readonly property var months: {
        const out = [];
        for (let week = 0; root.year && week * 7 <= root.today; week++) {
            const last = root.dateOf(week * 7 + 6);
            if (last.getDate() < 8)
                out.push({ week: week, name: root.w.locale.toString(last, "MMM").replace(".", "").toUpperCase() });
        }
        return out;
    }

    function part(n: int): real {
        return n > 0 ? 0.12 + 0.88 * Math.sqrt(n / root.most) : 0;
    }

    function dateOf(i: int): date {
        const [y, m, d] = root.year.first.split("-").map(Number);
        return new Date(y, m - 1, d + i);
    }

    function play(): void {
        if (!root.year || beat.running)
            return;
        beat.at = -9;
        beat.start();
        if (root.w.settings.sound && !root.w.trial)
            root.w.ask(["tune", Array.from({ length: 371 }, (_, i) => String.fromCharCode(97 + (root.days[i] > 0 ? Math.round(2 + 8 * Math.sqrt(root.days[i] / root.most)) : 0))).join("")], 0, () => {});
    }

    function load(): void {
        root.w.ask(["github", String(root.w.settings.user ?? "").trim()], 1500, said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok)
                root.year = said;
        });
    }

    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 1800000
        onTriggered: root.load()
    }
    Connections {
        function onSettingsChanged(): void {
            again.restart();
        }

        target: root.w
    }
    Timer {
        id: again

        interval: 900
        onTriggered: root.load()
    }
    // The drum passes the comb, a week each beat, as fast as the tune (local.py)
    Timer {
        id: beat

        property int at: -9

        interval: 170
        repeat: true
        onTriggered: {
            beat.at++;
            if (beat.at > 53)
                beat.stop();
        }
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
    }

    // The year as a picture for the shader, a pixel a day. Red: work, green: a month begins, blue: every other month
    Image {
        id: map

        visible: false
        retainWhileLoading: true
        source: {
            const starts = root.months.map(m => m.week), pixels = [];
            for (let i = 0; i < 371; i++) {
                const week = i % 53, day = Math.floor(i / 53), n = starts.filter(s => s <= week).length;
                pixels.push(Math.round(255 * root.part(root.days[week * 7 + day] ?? 0)), starts.includes(week) ? 255 : 0, n % 2 * 255);
            }
            return `data:image/x-portable-pixmap,P3%2053%207%20255%20${pixels.join("%20")}`;
        }
    }

    Forge {
        id: drum

        property var source: map
        property real known: root.year ? 1 : 0
        property real play: drum.moves && beat.running && beat.at >= 0 ? Math.min(52, beat.at) : -1
        // Today's stone comes and goes with the small steps of the light, and the great one with it. After a click that one charges
        // until the first week sounds, then burns as each does
        property real pulse: 0.5 + 0.5 * Math.sin(drum.time * 32.7)
        property real burn: drum.play >= 0 ? 0.15 + 0.85 * root.part(Math.max(0, ...root.days.slice(drum.play * 7, drum.play * 7 + 7))) : drum.moves && beat.running && beat.at < 0 ? 0.3 + 0.08 * (beat.at + 9) : 0.2 + 0.25 * drum.pulse
        property vector2d today: root.at(root.today)
        property vector2d point: root.at(root.pointed)

        anchors.fill: parent
        w: root.w
        kind: "drum"
        pace: beat.running ? 2000 : 500 // the beats are enough to draw
    }
    function at(i: int): vector2d {
        return i < 0 ? Qt.vector2d(-1, -1) : Qt.vector2d(Math.floor(i / 7), i % 7);
    }

    component Words: Ink {
        property real gap: 1.5

        height: 20
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: px, letterSpacing: gap })
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 9
        px: 15
        tone: "#f6e2ae"
        style: Text.Raised
        styleColor: "#050a18"
    }

    // A month stands over its first week; the last one only if there is room
    Repeater {
        model: root.months.filter(m => m.week < 51)

        Words {
            required property var modelData
            required property int index
            readonly property int next: root.months[index + 1]?.week ?? 53

            x: 408 + 9.7 * (modelData.week - 26.5)
            y: 27.5
            width: Math.min(42, 9.7 * (next - modelData.week) - 3)
            minimumPixelSize: 7
            px: 12
            gap: 1
            tone: "#e0bd74"
            text: modelData.name
        }
    }
    Words {
        x: 176
        y: 199
        width: root.year ? 286 : 432
        text: (root.year ? root.w.tr("%1 contributions in a year").arg(root.year.total.toLocaleString(root.w.locale, "f", 0)) : root.w.tr(root.error || "Reading the year…")).toUpperCase()
    }
    Words {
        visible: root.year !== null
        x: 468
        y: 199
        width: 141
        horizontalAlignment: Text.AlignRight
        tone: "#a9e6ff"
        text: {
            if (root.pointed >= 0)
                return `${root.w.locale.toString(root.dateOf(root.pointed), "ddd d MMM").replace(/\./g, "")} · ${root.days[root.pointed]}`.toUpperCase();
            const n = root.days[root.today] ?? 0;
            return (n > 0 ? root.w.tr("%1 today").arg(n) : root.w.tr("Nothing yet today")).toUpperCase();
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.year ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: mouse => {
            // The drum is round; the numbers are those of the shader
            const turned = Math.asin(Math.max(-1, Math.min(1, (mouse.y - 105) / 64)));
            const day = Math.round(turned / 0.3 + 3), week = Math.floor((mouse.x - 407) / 10 / (1 - 0.06 * (1 - Math.cos(turned))) + 26.5);
            root.pointed = day >= 0 && day < 7 && week >= 0 && week < 53 && week * 7 + day <= root.today ? week * 7 + day : -1;
        }
        onExited: root.pointed = -1
        onClicked: mouse => {
            if (!root.year)
                root.load();
            else if (mouse.button === Qt.RightButton)
                root.w.openLink(`https://github.com/${root.year.user}`);
            else
                root.play();
        }
    }
}
