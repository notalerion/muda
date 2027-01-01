// SPDX-License-Identifier: GPL-3.0-or-later
// From: PointerRings.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property ShellScreen modelData

    screen: root.modelData
    color: "transparent"
    mask: Region {}

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    WlrLayershell.namespace: "muda-notice-flash"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    FlashSheet {
        anchors.fill: parent
    }
}
