// SPDX-License-Identifier: GPL-3.0-or-later
// The curve that is heard, with its ten points. Every style colours it; `dotted` draws it in dots.
// A point: drag it, turn the wheel over it (after a click), double click for zero; with the keyboard left and right
// choose it, up and down move it.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "equaliser.js" as Sums

Item {
    id: root

    property var gains: Sums.flat()
    property bool lit: true
    // Only a picture
    property bool still: false
    property bool dotted: false
    property color ink: "white"
    property color soft: "gray"
    property color grid: "#30808080"
    property color accent: "white"
    // Inside the points
    property color back: "black"
    property font font
    property real thickness: 2.5
    property real pointSize: 14

    property int chosen: -1
    property bool dragging: false

    signal moved(index: int, gain: real)

    readonly property real head: root.still ? 4 : root.pointSize / 2 + 4
    readonly property real foot: root.still ? 4 : words.height + root.pointSize / 2 + 8
    readonly property real side: root.still ? 0 : units.width + 8
    readonly property real plotWidth: root.width - root.side
    readonly property real plotHeight: root.height - root.head - root.foot
    readonly property real step: root.plotWidth / Sums.bands.length
    // A little room above: bands next to each other add up
    readonly property real limit: Sums.range + 2
    readonly property var line: Sums.curve(root.gains, root.dotted ? 60 : 121)

    activeFocusOnTab: !root.still
    implicitHeight: root.still ? 48 : 200

    function yOf(gain: real): real {
        return root.head + root.plotHeight * (0.5 - Math.max(-1, Math.min(1, gain / root.limit)) / 2);
    }

    function xOf(index: int): real {
        return root.side + root.step * (index + 0.5);
    }

    function put(index: int, gain: real): void {
        const next = Math.max(-Sums.range, Math.min(Sums.range, Math.round(gain * 2) / 2));
        root.chosen = index;
        if (next !== root.gains[index])
            root.moved(index, next);
    }

    Keys.onPressed: event => {
        const now = Math.max(0, root.chosen);
        if (event.key === Qt.Key_Left)
            root.chosen = Math.max(0, now - 1);
        else if (event.key === Qt.Key_Right)
            root.chosen = Math.min(Sums.bands.length - 1, root.chosen + 1);
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
            root.put(now, root.gains[now] + (event.key === Qt.Key_Up ? 0.5 : -0.5));
        else
            return;
        event.accepted = true;
    }

    TextMetrics {
        id: units

        font: root.font
        text: "+12"
    }

    // Lines at +12, +6, 0, -6, -12 dB
    Repeater {
        model: root.still ? [0] : [12, 6, 0, -6, -12]

        Item {
            id: level

            required property int modelData

            y: Math.round(root.yOf(level.modelData))
            width: root.width

            Rectangle {
                x: root.side
                width: root.plotWidth
                height: 1
                visible: !root.dotted
                color: root.grid
                opacity: level.modelData === 0 ? 1 : 0.5
            }

            Text {
                width: units.width
                anchors.verticalCenter: parent.top
                visible: !root.still
                horizontalAlignment: Text.AlignRight
                text: level.modelData > 0 ? `+${level.modelData}` : level.modelData
                color: root.soft
                font: root.font
            }
        }
    }

    // Drawn plainly: the surface from the zero line, and the line
    Shape {
        anchors.fill: parent
        visible: !root.dotted
        opacity: root.lit ? 1 : 0.4
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: Qt.alpha(root.accent, 0.16)

            PathPolyline {
                path: {
                    const all = root.line.map((g, i) => Qt.point(root.side + root.plotWidth * i / (root.line.length - 1), root.yOf(g)));
                    return [Qt.point(root.side, root.yOf(0)), ...all, Qt.point(root.width, root.yOf(0)), Qt.point(root.side, root.yOf(0))];
                }
            }
        }

        ShapePath {
            strokeColor: root.accent
            strokeWidth: root.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: root.line.map((g, i) => Qt.point(root.side + root.plotWidth * i / (root.line.length - 1), root.yOf(g)))
            }
        }
    }

    // Drawn in dots: a field, and the curve on it
    Repeater {
        model: root.dotted && !root.still ? Sums.bands.length * 9 : 0

        Rectangle {
            required property int index

            x: root.xOf(index % 10) - 1
            y: root.yOf((Math.floor(index / 10) - 4) * 3) - 1
            width: 2
            height: 2
            radius: 1
            color: root.grid
        }
    }

    Repeater {
        model: root.dotted ? root.line.length : 0

        Rectangle {
            required property int index

            x: root.side + root.plotWidth * index / (root.line.length - 1) - width / 2
            y: root.yOf(root.line[index] ?? 0) - height / 2
            width: root.thickness
            height: width
            radius: width / 2
            color: root.accent
            opacity: root.lit ? 1 : 0.4
        }
    }

    Text {
        id: words

        visible: false
        text: "16k"
        font: root.font
    }

    Repeater {
        model: root.still ? 0 : Sums.bands.length

        Item {
            id: band

            required property int index
            readonly property real gain: root.gains[band.index] ?? 0
            readonly property bool held: area.pressed
            readonly property bool shown: area.containsMouse || band.held || (root.activeFocus && root.chosen === band.index)

            x: root.xOf(band.index) - width / 2
            width: root.step
            height: root.height

            Rectangle {
                x: band.width / 2 - width / 2
                y: root.yOf(band.gain) - height / 2
                width: band.shown ? root.pointSize + 4 : root.pointSize
                height: width
                radius: width / 2
                color: band.held ? root.accent : root.back
                border.width: root.dotted ? 1.5 : 2.5
                border.color: root.lit ? (band.shown ? root.ink : root.accent) : root.soft
            }

            // The number stands beside the point, on the side with room
            Rectangle {
                visible: band.shown
                x: band.width / 2 - width / 2
                y: root.yOf(band.gain) + (band.gain > 6 ? root.pointSize : -root.pointSize - height)
                z: 2
                width: number.implicitWidth + 12
                height: number.implicitHeight + 6
                radius: height / 2
                color: root.ink

                Text {
                    id: number

                    anchors.centerIn: parent
                    text: `${band.gain > 0 ? "+" : ""}${band.gain} dB`
                    color: root.back
                    font: root.font
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                text: Sums.labels[band.index]
                color: band.shown ? root.ink : root.soft
                font: root.font
            }

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                // Or the page under it takes the movement and scrolls
                preventStealing: true
                cursorShape: Qt.SizeVerCursor
                onPressed: mouse => {
                    root.forceActiveFocus();
                    root.chosen = band.index;
                    root.dragging = true;
                    root.put(band.index, area.gainAt(mouse.y));
                }
                onPositionChanged: mouse => {
                    if (area.pressed)
                        root.put(band.index, area.gainAt(mouse.y));
                }
                onReleased: root.dragging = false
                onCanceled: root.dragging = false
                onDoubleClicked: root.put(band.index, 0)
                // Only once the picture was clicked: else scrolling the page over it would change the sound
                onWheel: wheel => {
                    wheel.accepted = root.activeFocus;
                    if (root.activeFocus)
                        root.put(band.index, band.gain + (wheel.angleDelta.y > 0 ? 0.5 : -0.5));
                }

                function gainAt(y: real): real {
                    return (0.5 - (y - root.head) / root.plotHeight) * 2 * root.limit;
                }
            }
        }
    }
}
