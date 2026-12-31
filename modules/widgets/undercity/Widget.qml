// SPDX-License-Identifier: GPL-3.0-or-later
// The time painted on a wall (kit/shaders/paint-wall.frag), the rest written over it by hand. When the minute changes the new
// numerals are painted stroke by stroke; now and then the lines shiver for a moment, as in drawings made frame by frame
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string time: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm ap" : "HH:mm").split(" ")[0].padStart(5, " ")
    readonly property vector4d digits: {
        const of = i => root.time[i] === " " ? -1 : Number(root.time[i]);
        return Qt.vector4d(of(0), of(1), of(3), of(4));
    }
    readonly property bool moves: root.w.live && Number(root.w.services.system?.motionScale ?? 1) > 0
    property int boil: 0

    Now {
        id: now

        live: root.w.live
    }
    Timer {
        id: shiver

        property int left: 0

        running: root.moves
        repeat: true
        interval: shiver.left > 0 ? 130 : 9000
        onTriggered: {
            shiver.left = shiver.left > 0 ? shiver.left - 1 : 6;
            root.boil = shiver.left % 3;
        }
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/SedgwickAveDisplay-Regular.ttf")
    }

    ShaderEffect {
        id: wall

        property vector2d size: Qt.vector2d(root.width, root.height)
        property vector4d digits: root.digits
        property vector4d fresh: Qt.vector4d(0, 0, 0, 0)
        property real grow: 1 // painted in 11 drawings, each held
        property real boil: root.boil
        property color coat: "#130d1c"
        property color scribble: "#19b2ff"
        property color main_: "#ff2f92"
        property color chalk: "#c8ff35"
        property vector4d old: root.digits

        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../kit/shaders/paint-wall.frag.qsb")
        layer.enabled: width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
        onDigitsChanged: {
            const a = wall.old, b = wall.digits;
            wall.old = b;
            if (!root.moves)
                return;
            wall.fresh = Qt.vector4d(a.x !== b.x ? 1 : 0, a.y !== b.y ? 1 : 0, a.z !== b.z ? 1 : 0, a.w !== b.w ? 1 : 0);
            wall.grow = 0;
        }

        Connections {
            target: root

            function onMovesChanged(): void {
                if (!root.moves)
                    wall.grow = 1;
            }
        }

        Timer {
            running: root.moves && wall.grow < 1
            repeat: true
            interval: 90
            onTriggered: wall.grow = Math.min(1, wall.grow + 0.091)
        }
    }

    component Hand: Ink {
        id: hand

        height: 40
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: hand.px, letterSpacing: 1 })
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 14
        layer.enabled: true
        layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        layer.smooth: true
        layer.effect: ShaderEffect {
            property vector2d size: Qt.vector2d(hand.width, hand.height)
            property real boil: root.boil

            fragmentShader: Qt.resolvedUrl("../kit/shaders/paint-ink.frag.qsb")
        }
    }

    Hand {
        x: 26
        y: 9
        width: 236
        px: 34
        rotation: -3.5
        tone: "#c8ff35"
        text: root.w.locale.toString(now.date, "dddd")
    }
    Hand {
        x: 288
        y: 242
        width: 240
        horizontalAlignment: Text.AlignRight
        px: 31
        rotation: -2.5
        tone: "#ffffff"
        text: root.w.locale.toString(now.date, root.w.locale.name === "en_US" ? "MMMM d" : "d MMMM")
    }
    Hand {
        visible: Boolean(root.w.services.weather?.temp)
        x: 24
        y: 243
        width: 244
        px: text.length > 24 ? 17 : 27
        rotation: 1.5
        fontSizeMode: Text.Fit
        wrapMode: Text.Wrap
        maximumLineCount: 2
        lineHeight: 0.8
        minimumPixelSize: 13
        tone: "#4cc8ff"
        text: `${root.w.services.weather?.temp ?? ""} ${root.w.services.weather?.description ?? ""}`
    }
}
