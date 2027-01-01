// SPDX-License-Identifier: GPL-3.0-or-later
// From: RecordingOverlay.qml, its count
// The seconds until the screen is taken, at the upper edge of the screen that was asked, without a look: the style draws `content`.
// It takes neither pointer nor keyboard, so menus stay open under it, and it is gone before the picture
import QtQuick
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: root

    required property ShellScreen screen
    required property var capture
    required property string style
    required property Component content

    active: root.capture.waiting > 0 && root.screen?.name === root.capture.waitScreen

    // qmllint disable uncreatable-type
    component: PanelWindow {
        // qmllint enable uncreatable-type
        screen: root.screen
        color: "transparent"
        implicitWidth: drawn.implicitWidth
        implicitHeight: drawn.implicitHeight
        anchors.top: true
        margins.top: 16
        mask: Region {}

        WlrLayershell.namespace: `muda-capture-count-${root.style}`
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Loader {
            id: drawn

            sourceComponent: root.content
        }
    }
}
