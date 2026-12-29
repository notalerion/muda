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

    property bool leaving: false
    onActiveChanged: {
        root.leaving = !root.active;
        if (root.leaving)
            gone.restart();
        else
            gone.stop();
    }

    Timer {
        id: gone

        interval: Motion.panelOut + 50
        onTriggered: root.leaving = false
    }

    Loader {
        active: root.active || root.leaving
        sourceComponent: Variants {
            model: Quickshell.screens
            // qmllint disable uncreatable-type
            delegate: PanelWindow {
                // qmllint enable uncreatable-type
                id: win

                required property ShellScreen modelData
                readonly property bool speaks: root.focusScreenName === "" || win.modelData.name === root.focusScreenName
                // The motion begins with a window that is on the screen, or its first part is never seen
                property bool ready: false
                readonly property bool shown: root.active && win.ready

                screen: modelData

                anchors {
                    top: true
                    left: true
                    right: true
                    bottom: true
                }

                color: "transparent"
                WlrLayershell.namespace: "muda-polkit-windows"
                WlrLayershell.keyboardFocus: win.speaks && root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.exclusionMode: ExclusionMode.Ignore

                FrameAnimation {
                    running: !win.ready && win.backingWindowVisible
                    onTriggered: {
                        if (currentFrame >= 2)
                            win.ready = true;
                    }
                }

                // The other screens only get dark
                Rectangle {
                    anchors.fill: parent
                    visible: !win.speaks
                    color: "black"
                    opacity: win.shown ? 0.7 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.panelOut
                        }
                    }
                }

                Loader {
                    anchors.fill: parent
                    active: win.speaks
                    sourceComponent: root.contentComponent
                    onLoaded: item.shown = Qt.binding(() => win.shown)
                }
            }
        }
    }
}
