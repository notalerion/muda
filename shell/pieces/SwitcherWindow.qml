// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/altTab, where each style had its own
// The window of a SwitcherSurface. The style says how large it is and puts its SwitcherContent inside.
import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var surface
    required property SwitcherContent view

    screen: root.surface.screen
    visible: root.surface.visible
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.namespace: root.surface.surfaceNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: root.surface.visible && root.surface.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: root.view

        function onCloseRequested(): void {
            root.surface.closeSlot();
        }

        function onClosed(): void {
            root.surface.leftScreen();
        }
    }
}
