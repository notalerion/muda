// SPDX-License-Identifier: GPL-3.0-or-later
// The shell of the pendant (shaders/alerion-shell.frag). A rib is an hour: pale while only the computer was on, dyed as far as
// you committed in it; hours to come are still a drawing. A click shows the days before
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var commits: ({})
    property string error: ""
    property bool past: false
    property var over: null
    readonly property string today: Qt.formatDate(now.date, "yyyy-MM-dd")
    readonly property var before: Array.from({ length: 12 }, (_, i) => new Date(now.date.getFullYear(), now.date.getMonth(), now.date.getDate() - 12 + i))
    readonly property int most: Object.keys(root.commits).reduce((m, d) => Math.max(m, ...root.commits[d]), 6)

    // 24 numbers from 0 to 1
    function hours(day: string): var {
        const c = root.commits[day] ?? [], on = root.w.store.here?.[day] ?? [];
        return Array.from({ length: 24 }, (_, h) => c[h] > 0 ? 0.25 + 0.75 * Math.sqrt(c[h] / root.most) : on[h] > 0 ? 0.04 + 0.012 * on[h] : 0);
    }

    function sum(day: string): int {
        return (root.commits[day] ?? []).reduce((a, b) => a + b, 0);
    }

    function words(day: string): string {
        const n = root.sum(day), on = (root.w.store.here?.[day] ?? []).filter(m => m > 0).length;
        return n > 0 ? (n === 1 ? root.w.tr("%1 commit") : root.w.tr("%1 commits")).arg(n) : on > 0 ? root.w.tr("%1 h here").arg(on) : root.w.tr("A quiet day");
    }

    function load(): void {
        root.w.ask(["commits", String(root.w.settings.folder ?? ""), "13"], 240, said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok && JSON.stringify(said.days) !== JSON.stringify(root.commits))
                root.commits = said.days;
        });
    }

    Now {
        id: now

        live: root.w.live
    }
    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 600000
        onTriggered: root.load()
    }
    // Five minutes with somebody at the computer; two shells on the desktop count once
    Timer {
        running: root.w.live && !root.w.trial
        repeat: true
        interval: 300000
        onTriggered: {
            const s = root.w.store, at = Date.now();
            if (presence.item?.away || at - (s.at ?? 0) < 240000)
                return;
            const here = {}, days = Object.keys(s.here ?? {}).sort().slice(-20);
            days.forEach(d => here[d] = s.here[d]);
            const mine = [...(here[root.today] ?? Array(24).fill(0))];
            mine[new Date().getHours()]++;
            here[root.today] = mine;
            root.w.save({ at, here });
        }
    }
    Loader {
        id: presence

        source: "Presence.qml"
    }
    Boil {
        id: boil

        w: root.w
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
    }

    component Shell: ShaderEffect {
        property string dayName: root.today
        readonly property var all: root.hours(dayName)
        property real now: 24
        property real chain: 0
        property real drawing: 0
        property var early: Qt.matrix4x4(...all.slice(0, 16))
        property vector4d late: Qt.vector4d(...all.slice(16, 20))
        property vector4d last: Qt.vector4d(...all.slice(20, 24))
        property vector2d size: Qt.vector2d(300, 260)

        width: 300
        height: 260
        fragmentShader: Qt.resolvedUrl("shaders/alerion-shell.frag.qsb")
        layer.enabled: visible && width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }

    ShaderEffect {
        property real drawing: boil.step
        property real awake: root.past ? 0.25 : 1
        property real reach: 128
        property color signal: "#c8284f"
        property vector2d mid: Qt.vector2d(150, 142)
        property vector2d size: Qt.vector2d(width, height)

        width: 300
        height: 290
        fragmentShader: Qt.resolvedUrl("../kit/shaders/alerion-ground.frag.qsb")
        layer.enabled: visible && width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }
    Repeater {
        model: root.past ? [] : [[0, 56, 108], [6, 60, 204], [12, 150, 243], [18, 240, 204]]

        Ink {
            required property var modelData

            x: modelData[1] - 20
            y: modelData[2] - 10
            width: 40
            height: 20
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font: ({ family: letters.font.family, pixelSize: 16 })
            tone: modelData[0] === Math.floor(now.date.getHours() / 6) * 6 ? "#a9f4ff" : "#f3e6df"
            style: Text.Outline
            styleColor: "#160d20"
            text: modelData[0]
        }
    }

    Shell {
        visible: !root.past
        now: now.date.getHours()
        chain: 1
        drawing: boil.step
    }
    Grid {
        visible: root.past
        x: 2
        y: 14
        columns: 4

        Repeater {
            model: root.past ? root.before : []

            Item {
                id: old

                required property var modelData
                readonly property string name: Qt.formatDate(old.modelData, "yyyy-MM-dd")

                width: 74
                height: 80

                Shell {
                    dayName: old.name
                    x: -3
                    width: 80
                    height: 70
                }
                Ink {
                    y: 64
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font: ({ family: letters.font.family, pixelSize: 12 })
                    tone: root.over === old.name ? "#ff9cc8" : "#f3e6df"
                    style: Text.Outline
                    styleColor: "#160d20"
                    text: root.w.locale.toString(old.modelData, "ddd d")
                }
                HoverHandler {
                    onHoveredChanged: root.over = hovered ? old.name : null
                }
            }
        }
    }

    Brushed {
        w: root.w
        y: 256
        width: 300
        height: 54
        boil: boil.step
        signal_: "#ff2f92"
        text: root.error !== "" ? root.w.tr(root.error) : root.words(root.past && root.over ? root.over : root.today)
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.past = !root.past
    }
}
