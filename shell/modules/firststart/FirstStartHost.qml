// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The window of the first start; nothing of it is loaded while it is closed
Scope {
    id: root

    readonly property var service: SettingsKit.services?.firstStart ?? null

    Binding {
        target: Look
        property: "neutral"
        value: root.service?.open ?? false
    }

    LazyLoader {
        active: root.service?.open ?? false

        FloatingWindow {
            title: Tr.tr("Welcome")
            color: Look.windowBg
            implicitWidth: 1040
            implicitHeight: 700
            // One size only: such a window floats
            minimumSize: Qt.size(1040, 700)
            maximumSize: Qt.size(1040, 700)
            onVisibleChanged: {
                if (!visible)
                    root.service.finish();
            }

            FirstStart {
                anchors.fill: parent
                service: root.service
            }
        }
    }
}
