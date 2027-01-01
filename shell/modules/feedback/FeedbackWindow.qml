// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

FloatingWindow {
    id: window

    readonly property var diag: SettingsKit.services?.diagnostics ?? null
    // Away for a moment while the picture of the screen is taken
    property bool aside: false

    title: Tr.tr("Report a problem")
    color: Look.windowBg
    visible: !window.aside
    implicitWidth: 560
    implicitHeight: 640
    // One size only: such a window floats
    minimumSize: Qt.size(560, 640)
    maximumSize: Qt.size(560, 640)
    onVisibleChanged: {
        if (!visible && !window.aside)
            window.diag.asking = false;
    }
    Component.onDestruction: window.diag?.discard()

    FeedbackView {
        anchors.fill: parent
        diag: window.diag
        screenName: window.screen?.name ?? ""
        onAside: away => window.aside = away
        onDone: window.diag.asking = false
    }
    LookClose {
        onClicked: window.diag.asking = false
    }
}
