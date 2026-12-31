// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/privacy/DiagnosticsPage.qml, component Graph
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

// A course over time. source: services.diagnostics, which: 0 memory, 1 processor
ConnectedRect {
    id: root

    property string label
    property var source: null
    property int which

    useKitChrome: kitLoader.used
    Layout.fillWidth: true
    implicitHeight: kitLoader.used ? kitLoader.implicitHeight : words.implicitHeight + 64 + Tokens.padding.medium * 3

    KitLoader {
        id: kitLoader

        row: root
        name: "GraphRow"
    }

    RowLayout {
        id: words

        visible: !kitLoader.used
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased

        StyledText {
            Layout.fillWidth: true
            text: root.label
            font: Tokens.font.body.small
        }

        StyledText {
            text: root.source?.reading(root.which, hover.hovered ? hover.point.position.x / plot.width : -1) ?? ""
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
        }
    }

    Item {
        id: plot

        visible: !kitLoader.used
        anchors.left: words.left
        anchors.right: words.right
        anchors.top: words.bottom
        anchors.topMargin: Tokens.padding.medium
        height: 64

        HoverHandler {
            id: hover
        }

        Rectangle {
            visible: hover.hovered
            x: hover.point.position.x
            width: 1
            height: parent.height
            color: Colours.palette.outlineVariant
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 2
                strokeColor: Colours.palette.primary
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                PathMultiline {
                    paths: root.source?.lines(root.which, plot.width, plot.height) ?? []
                }
            }
        }
    }
}
