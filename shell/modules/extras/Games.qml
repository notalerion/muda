// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

FloatingWindow {
    id: root

    readonly property var games: SettingsKit.services?.games ?? null

    title: Tr.tr("Games")
    color: Look.windowBg
    implicitWidth: 1100
    implicitHeight: 720
    minimumSize: Qt.size(640, 420)
    onVisibleChanged: {
        if (!visible)
            root.games.open = false;
    }

    GamesWindow {
        anchors.fill: parent
        games: root.games
        onDone: root.games.open = false
    }
    LookClose {
        onClicked: root.games.open = false
    }
}
