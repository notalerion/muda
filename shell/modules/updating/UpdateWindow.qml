// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The window of an update that runs. Closing it does not stop anything
FloatingWindow {
    id: window

    readonly property var updates: SettingsKit.services?.updates ?? null

    title: Tr.tr("Updates")
    color: Look.windowBg
    implicitWidth: 520
    implicitHeight: page.implicitHeight + 56
    minimumSize: Qt.size(520, page.implicitHeight + 56)
    maximumSize: Qt.size(520, page.implicitHeight + 56)
    onVisibleChanged: {
        if (!visible)
            window.updates.showing = false;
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
        updates: window.updates
    }
}
