// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Scheme
import qs.modules.nexus
import qs.services

Scope {
    id: root

    LazyLoader {
        active: NetworkSignIn.open

        FloatingWindow {
            id: win

            readonly property int wanted: Math.max(200, Math.round(content.item?.implicitHeight ?? 0))

            title: NetworkSignIn.name
            color: SettingsKit.active ? SettingsKit.colorValue("windowBg", SettingsKit.colorValue("bg", Colours.tPalette.surface)) : Colours.tPalette.surface
            implicitWidth: 480
            implicitHeight: win.wanted
            // One size only: such a window floats
            minimumSize: Qt.size(480, win.wanted)
            maximumSize: Qt.size(480, win.wanted)

            onVisibleChanged: {
                if (!visible)
                    NetworkSignIn.close();
            }

            Loader {
                id: content

                width: parent.width
                focus: true
                sourceComponent: SignInContent {}

                Connections {
                    target: NetworkSignIn

                    function onOtherNetwork(): void {
                        content.active = false;
                        content.active = true;
                    }
                }
            }
        }
    }
}
