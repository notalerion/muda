// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property Component contentComponent
    property var services: Looks.services
    // Screen that shows the dialog and takes the keyboard; empty means every screen
    property string focusScreenName: ""
    property bool active: Boolean(root.services?.polkit?.active ?? false)

    Loader {
        active: root.active
        sourceComponent: Variants {
            model: Quickshell.screens
            // qmllint disable uncreatable-type
            delegate: PanelWindow {
                // qmllint enable uncreatable-type
                required property ShellScreen modelData
                screen: modelData

                anchors {
                    top: true
                    left: true
                    right: true
                    bottom: true
                }

                color: "transparent"
                WlrLayershell.namespace: "muda-polkit-windows"
                WlrLayershell.keyboardFocus: (root.focusScreenName === "" || modelData.name === root.focusScreenName) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.exclusionMode: ExclusionMode.Ignore

                Loader {
                    anchors.fill: parent
                    sourceComponent: root.contentComponent
                }
            }
        }
    }
}
