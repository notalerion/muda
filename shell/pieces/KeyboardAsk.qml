// SPDX-License-Identifier: GPL-3.0-or-later
// New: the rule of pieces/desktop/DesktopIcons.qml and modules/widgets/engine/OnDesktop.qml, once
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    required property bool held
    property bool asking: false
    readonly property int focus: !root.asking ? WlrKeyboardFocus.None : root.held ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    onHeldChanged: {
        if (!root.held)
            root.asking = false;
    }

    Connections {
        target: Hyprland

        function onActiveToplevelChanged(): void {
            if (Hyprland.activeToplevel)
                root.asking = false;
        }
    }

    Timer {
        running: root.asking && !root.held
        interval: 500
        onTriggered: root.asking = false
    }
}
