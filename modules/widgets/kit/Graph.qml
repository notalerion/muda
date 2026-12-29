// SPDX-License-Identifier: GPL-3.0-or-later
// A line of the last values. `peak`: the value at the upper edge, 0 for the largest one there is
import QtQuick
import QtQuick.Shapes

Rectangle {
    id: root

    property var values: []
    property var second: [] // thinner, such as uploads beside downloads
    property real peak: 1
    property int count: 60
    readonly property real most: root.peak > 0 ? root.peak : Math.max(1, ...root.values, ...root.second)

    radius: Kit.look.tileRadius
    color: Kit.look.tile
    clip: true

    function points(list: var, closed: bool): var {
        const w = root.width, h = root.height - 2;
        const out = list.map((v, i) => Qt.point(w - (list.length - 1 - i) * w / (root.count - 1), 1 + h - h * Math.max(0, Math.min(1, v / root.most))));
        if (out.length === 0)
            return [];
        return closed ? [Qt.point(out[0].x, h + 2), ...out, Qt.point(w, h + 2)] : out;
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillColor: Kit.look.fade(Kit.look.accent, 0.22)

            PathPolyline {
                path: root.points(root.values, true)
            }
        }
        ShapePath {
            strokeColor: Kit.look.accent
            strokeWidth: 1.5
            fillColor: "transparent"

            PathPolyline {
                path: root.points(root.values, false)
            }
        }
        ShapePath {
            strokeColor: Kit.look.sub
            strokeWidth: 1
            fillColor: "transparent"

            PathPolyline {
                path: root.points(root.second, false)
            }
        }
    }
}
