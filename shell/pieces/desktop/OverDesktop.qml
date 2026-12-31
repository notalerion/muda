// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Question.qml, the renaming, the trust question and the menu of DesktopIcons.qml, which each had this window
import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    property bool besideBars: false
    property bool typing: true

    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-desktop-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: root.besideBars ? ExclusionMode.Normal : ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
}
