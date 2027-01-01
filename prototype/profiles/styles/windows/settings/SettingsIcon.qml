// SPDX-License-Identifier: GPL-3.0-or-later
// Outlines: Microsoft Fluent UI System Icons 1.1.348 (MIT, see ../icons/LICENSE-MIT.txt),
// the "regular" set, drawn as filled shapes on their own 20 px or 16 px grid.
import QtQuick
import QtQuick.Shapes
import "signs.js" as Signs

Item {
    id: root

    property string name: ""
    property color color: "#ffffff"
    property real size: 20

    // Small symbols have their own drawing; scaling the 20 px one down makes it thin and blurred
    readonly property bool small: root.size <= 16 && Signs.path(root.name, true) !== ""
    readonly property int grid: root.small ? 16 : 20
    readonly property string svgPath: Signs.path(root.name, root.small)

    implicitWidth: root.size
    implicitHeight: root.size
    visible: root.svgPath !== ""

    Shape {
        width: root.grid
        height: root.grid
        x: Math.round((root.width - root.size) / 2)
        y: Math.round((root.height - root.size) / 2)
        scale: root.size / root.grid
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.color
            fillRule: ShapePath.WindingFill
            strokeColor: "transparent"
            strokeWidth: -1

            PathSvg {
                path: root.svgPath
            }
        }
    }
}
