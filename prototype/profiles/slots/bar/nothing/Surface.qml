// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: root.committed && root.shown ? root.reservedSize : 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property bool vert: Theme.barAt !== "top"
    readonly property int thickness: Theme.barThickness(root.tokens?.thickness)
    readonly property int margin: Theme.barMargin
    readonly property int reservedSize: root.shown ? Math.ceil((root.thickness + root.margin) * stage.s) : 1
    readonly property bool shown: Theme.barOn(root.screenNameKey)

    visible: root.committed
    color: "transparent"
    implicitWidth: root.reservedSize
    implicitHeight: root.reservedSize

    anchors {
        top: true
        left: true
        right: !root.vert
        bottom: root.vert
    }

    WlrLayershell.namespace: "muda-proto-bar-nothing"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Stage {
        id: stage

        grows: true
        screen: root.screen

        Loader {
            x: root.margin
            y: root.margin
            width: root.vert ? root.thickness : parent.width - root.margin * 2
            height: root.vert ? parent.height - root.margin * 2 : root.thickness
            active: root.shown
            sourceComponent: BarPill {
                tokens: root.tokens
                services: root.services
                bus: root.bus
                screen: root.screen
                vert: root.vert
                thickness: root.thickness
                reservedSize: root.reservedSize
                stageWidth: stage.width
                awake: root.committed
            }
        }
    }
}
