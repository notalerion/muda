// SPDX-License-Identifier: GPL-3.0-or-later
// A year on GitHub, pinned on a drum (kit/shaders/hex-drum.frag). A click plays it, a right click opens the profile
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var year: null // { user, total, first, days }
    property string error: ""
    property int week: -1 // under the pointer
    property int day: -1
    readonly property var days: root.year?.days ?? []
    readonly property int most: root.days.reduce((a, b) => Math.max(a, b), 1)
    readonly property int today: root.days.length - 1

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

    Canvas {
        id: pins

        width: 53
        height: 7
        visible: false
        onPaint: {
            const c = pins.getContext("2d");
            c.clearRect(0, 0, 53, 7);
            root.days.forEach((n, i) => {
                c.fillStyle = Qt.rgba(root.part(n), 0, 0, 1);
                c.fillRect(Math.floor(i / 7), i % 7, 1, 1);
            });
        }

        Connections {
            function onDaysChanged(): void {
                pins.requestPaint();
            }

            target: root
        }
    }
    ShaderEffectSource {
        id: map

        sourceItem: pins
        textureSize: Qt.size(53, 7)
        smooth: false
    }

    Forge {
        property var source: map
        property real known: root.year ? 1 : 0
        property real play: beat.running && beat.at >= 0 ? beat.at : -1
        property real week: Math.floor(root.today / 7)
        property real day: root.today % 7

        y: 14
        width: 640
        height: 230
        w: root.w
        kind: "drum"
    }

    component Words: Ink {
        height: 18
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: px, letterSpacing: 0.8 })
        px: 14
        tone: "#f6e2ae"
        style: Text.Raised
        styleColor: "#050a18"
    }

    // A month stands over its first week
    Repeater {
        model: root.year ? 12 : 0

        Words {
            required property int index
            readonly property date first: {
                const d = root.dateOf(0);
                return new Date(d.getFullYear(), d.getMonth() + index + 1, 1);
            }
            readonly property int at: Math.round((first.getTime() - root.dateOf(0).getTime()) / 86400000)

            visible: at >= 0 && at <= root.today - 10
            x: 54 + 10 * Math.floor(at / 7)
            y: -3
            px: 13
            style: Text.Outline
            text: root.w.locale.toString(first, "MMM")
        }
    }
    Words {
        x: 44
        y: 207
        width: 330
        text: !root.year ? root.error === "" ? root.w.tr("Reading the year…") : root.w.tr(root.error) : root.w.tr("%1 contributions in a year").arg(root.year.total.toLocaleString(root.w.locale, "f", 0))
    }
    Words {
        readonly property int i: root.week * 7 + root.day

        visible: root.year !== null
        x: 380
        y: 207
        width: 216
        horizontalAlignment: Text.AlignRight
        tone: "#a9e6ff"
        text: {
            if (root.week >= 0 && i >= 0 && i <= root.today)
                return `${root.w.locale.toString(root.dateOf(i), "ddd d MMM")} · ${root.days[i]}`;
            const n = root.days[root.today] ?? 0;
            return n > 0 ? root.w.tr("%1 today").arg(n) : root.w.tr("Nothing yet today");
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.year ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: mouse => {
            const w = Math.floor((mouse.x - 54) / 10), s = (mouse.y - 106) / 74;
            root.week = w >= 0 && w < 53 && Math.abs(s) < 1 ? w : -1;
            root.day = Math.max(0, Math.min(6, Math.round(3 + Math.asin(Math.max(-1, Math.min(1, s))) / 0.375)));
        }
        onExited: root.week = -1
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
