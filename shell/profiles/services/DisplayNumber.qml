// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Scheme
import qs.services

// "Identify" of Settings > Display: the number of a screen, large, in its lower left corner
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property ShellScreen modelData
    property int number: 0

    screen: root.modelData
    color: "transparent"
    implicitWidth: 200
    implicitHeight: 200
    mask: Region {}

    anchors {
        left: true
        bottom: true
    }

    WlrLayershell.margins.left: 24
    WlrLayershell.margins.bottom: 72
    WlrLayershell.namespace: "muda-display-number"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Colours.palette.surface
        border.width: 1
        border.color: Colours.palette.outlineVariant

        Text {
            anchors.centerIn: parent
            text: root.number
            color: Colours.palette.onSurface
            font.pixelSize: 128
            font.weight: Font.DemiBold
        }
    }
}
