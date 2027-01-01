// SPDX-License-Identifier: GPL-3.0-or-later
// Dot-matrix icons adapted from dotware (nothing-dots SVG grids, GPL-3.0)
// until Muda-Nothing (@icons-) ships the full system icon theme.
import QtQuick
import QtQuick.Shapes
import "signs.js" as Signs

Item {
    id: root

    property string name: ""
    property color color: "#f2f2f2"
    property color accentColor: root.color
    property real size: 16

    implicitWidth: root.size
    implicitHeight: root.size

    readonly property var glyphData: Signs.sign(root.name)

    readonly property real dotRadius: root.size <= 14 ? 1.15 : (root.size <= 16 ? 1.05 : 0.95)

    function dotsToPath(coords: var, r: real): string {
        if (!coords || coords.length < 2)
            return "";
        let out = "";
        for (let i = 0; i + 1 < coords.length; i += 2) {
            const cx = Number(coords[i]);
            const cy = Number(coords[i + 1]);
            const lx = Math.round((cx - r) * 100) / 100;
            const rx = Math.round((cx + r) * 100) / 100;
            out += `M ${lx} ${cy} A ${r} ${r} 0 1 0 ${rx} ${cy} A ${r} ${r} 0 1 0 ${lx} ${cy} Z `;
        }
        return out;
    }

    readonly property string primaryPath: root.dotsToPath(root.glyphData ? root.glyphData.p : null, root.dotRadius)
    readonly property string dimPath: root.dotsToPath(root.glyphData ? root.glyphData.d : null, root.dotRadius)
    readonly property string highlightPath: root.dotsToPath(root.glyphData ? root.glyphData.h : null, root.dotRadius)

    visible: root.primaryPath !== "" || root.dimPath !== "" || root.highlightPath !== ""

    Shape {
        width: 22
        height: 22
        anchors.centerIn: parent
        scale: Math.min(root.width, root.height) / 22
        antialiasing: true

        ShapePath {
            fillColor: root.primaryPath !== "" ? root.color : "transparent"
            strokeColor: "transparent"
            strokeWidth: 0

            PathSvg {
                path: root.primaryPath
            }
        }

        ShapePath {
            fillColor: root.dimPath !== "" ? Qt.rgba(root.color.r, root.color.g, root.color.b, 0.42) : "transparent"
            strokeColor: "transparent"
            strokeWidth: 0

            PathSvg {
                path: root.dimPath
            }
        }

        ShapePath {
            fillColor: root.highlightPath !== "" ? root.accentColor : "transparent"
            strokeColor: "transparent"
            strokeWidth: 0

            PathSvg {
                path: root.highlightPath
            }
        }
    }
}
