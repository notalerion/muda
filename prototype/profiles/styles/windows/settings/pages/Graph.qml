// SPDX-License-Identifier: GPL-3.0-or-later
// From: DiagnosticsPage.qml, component Graph
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: graph

    property var page: null
    property var source: null
    property string title: ""
    property int which: 0

    width: (parent.width - 24) / 2
    height: 104

    Label {
        page: graph.page
        text: graph.title
    }
    Label {
        page: graph.page
        anchors.right: parent.right
        soft: true
        text: graph.source?.reading(graph.which, hover.hovered ? hover.point.position.x / plot.width : -1) ?? ""
    }
    Item {
        id: plot

        y: 32
        width: parent.width
        height: 72

        HoverHandler {
            id: hover
        }
        Rectangle {
            y: parent.height - 1
            width: parent.width
            height: 1
            color: graph.page.kit.dividerColor
        }
        Rectangle {
            visible: hover.hovered
            x: hover.point.position.x
            width: 1
            height: parent.height
            color: graph.page.kit.subfg
        }
        Repeater {
            model: graph.source?.bands ?? []

            Rectangle {
                required property var modelData

                x: modelData.from * plot.width
                y: plot.height + 3
                width: (modelData.to - modelData.from) * plot.width
                height: 3
                radius: 1.5
                color: graph.page.kit.subfg
            }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 2
                strokeColor: graph.page.kit.accent
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                PathMultiline {
                    paths: graph.source?.lines(graph.which, plot.width, plot.height) ?? []
                }
            }
        }
    }
}
