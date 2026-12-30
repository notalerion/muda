// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The window of an update that runs. Closing it does not stop anything
Scope {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null

    LazyLoader {
        active: root.updates?.showing ?? false

        FloatingWindow {
            id: window

            title: Tr.tr("Updates")
            color: Look.windowBg
            implicitWidth: 520
            implicitHeight: page.implicitHeight + 56
            minimumSize: Qt.size(520, page.implicitHeight + 56)
            maximumSize: Qt.size(520, page.implicitHeight + 56)
            onVisibleChanged: {
                if (!visible)
                    root.updates.showing = false;
            }

            MouseArea {
                anchors.fill: parent
                onPressed: window.startSystemMove()
            }
            UpdateProgress {
                id: page

                x: 28
                y: 28
                width: parent.width - 56
                updates: root.updates
            }
        }
    }
}
