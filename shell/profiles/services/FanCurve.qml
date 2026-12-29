// SPDX-License-Identifier: GPL-3.0-or-later
// How fast a fan turns at each temperature. A point goes up and down, never into the grey part:
// there the computer would get too hot. With the keyboard left and right choose a point, up and down move it.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property var hardware: null
    property var points: [] // [[degrees, percent]]
    property bool still: false
    property color ink: "white"
    property color soft: "gray"
    property color grid: "#30808080"
    property color accent: "white"
    property color back: "black"
    property font font
    property real pointSize: 14

    // While it is dragged
    property var moving: null
    property int chosen: -1
    readonly property var shown: root.moving ?? root.points
    readonly property real side: 40
    readonly property real foot: 24
    readonly property real plotWidth: root.width - root.side - 12
    readonly property real plotHeight: root.height - root.foot - 10

    signal moved(points: var)

    implicitHeight: 200
    activeFocusOnTab: !root.still

    function xOf(degrees: real): real {
        return root.side + (degrees - 20) / 80 * root.plotWidth;
    }

    function yOf(percent: real): real {
        return 10 + (1 - percent / 100) * root.plotHeight;
    }

    function moveTo(index: int, percent: real): var {
        const value = Math.max(0, Math.min(100, Math.round(percent)));
        // Others give way, so that it never falls
        return root.hardware.safe(root.points.map((p, i) => [p[0], i === index ? value : i > index ? Math.max(p[1], value) : Math.min(p[1], value)]));
    }

    Keys.onPressed: event => {
        if (root.still || root.points.length === 0)
            return;
        const at = Math.max(0, root.chosen);
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
            root.chosen = Math.max(0, Math.min(root.points.length - 1, root.chosen + (event.key === Qt.Key_Left ? -1 : 1)));
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
            root.moved(root.moveTo(at, root.points[at][1] + (event.key === Qt.Key_Up ? 5 : -5)));
        else
            return;
        event.accepted = true;
    }

    Repeater {
        model: [0, 50, 100]

        Item {
            id: row

            required property int modelData

            y: root.yOf(row.modelData)
            width: root.width

            Rectangle {
                x: root.side
                width: root.plotWidth
                height: 1
                color: root.grid
            }

            Text {
                width: root.side - 8
                y: -height / 2
                horizontalAlignment: Text.AlignRight
                text: row.modelData + "%"
                color: root.soft
                font: root.font
            }
        }
    }

    Repeater {
        model: [20, 40, 60, 80, 100]

        Text {
            required property int modelData

            x: root.xOf(modelData) - width / 2
            y: root.height - height
            text: modelData + "°"
            color: root.soft
            font: root.font
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillColor: root.grid

            PathPolyline {
                path: {
                    const floor = root.hardware?.fans.floor ?? [];
                    if (floor.length === 0)
                        return [];
                    return [Qt.point(root.xOf(floor[0][0]), root.yOf(0)), ...floor.map(p => Qt.point(root.xOf(p[0]), root.yOf(p[1]))), Qt.point(root.xOf(100), root.yOf(0))];
                }
            }
        }
        ShapePath {
            strokeWidth: 2.5
            strokeColor: root.accent
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: root.shown.length === 0 ? [] : [Qt.point(root.xOf(20), root.yOf(root.shown[0][1])), ...root.shown.map(p => Qt.point(root.xOf(p[0]), root.yOf(p[1]))), Qt.point(root.xOf(100), root.yOf(root.shown[root.shown.length - 1][1]))]
            }
        }
    }

    Repeater {
        model: root.still ? 0 : root.shown.length

        Rectangle {
            id: dot

            required property int index
            readonly property var point: root.shown[dot.index] ?? [0, 0]
            readonly property bool active: area.pressed || area.containsMouse || (root.activeFocus && root.chosen === dot.index)

            x: root.xOf(dot.point[0]) - width / 2
            y: root.yOf(dot.point[1]) - height / 2
            width: root.pointSize
            height: width
            radius: width / 2
            color: dot.active ? root.accent : root.back
            border.width: 2.5
            border.color: root.accent

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: dot.y < 30 ? parent.height + 4 : -height - 4
                visible: dot.active
                text: `${dot.point[0]}° · ${dot.point[1]}%`
                color: root.ink
                font: root.font
            }

            MouseArea {
                id: area

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.SizeVerCursor
                onPressed: {
                    root.forceActiveFocus();
                    root.chosen = dot.index;
                }
                onPositionChanged: event => {
                    if (area.pressed)
                        root.moving = root.moveTo(dot.index, 100 * (1 - (area.mapToItem(root, event.x, event.y).y - 10) / root.plotHeight));
                }
                onReleased: {
                    const next = root.moving;
                    root.moving = null;
                    if (next)
                        root.moved(next);
                }
                onCanceled: root.moving = null
            }
        }
    }
}
