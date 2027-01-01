// SPDX-License-Identifier: GPL-3.0-or-later
// New: made of shell/modules/look like NewScreen.qml beside it, which asks on the main screen; this asks "Keep?" on the screen it is about
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.utils

Scope {
    id: root

    // Seconds left to answer; 0: no clock runs
    property alias left: count.left
    property string where: ""
    property string question: ""
    property string words: ""
    property string keepText: Tr.tr("Keep")
    property string backText: Tr.tr("Back")
    // The one that loses nothing stands out
    property bool backFirst: false

    signal kept()
    signal dropped()

    Countdown {
        id: count

        onOver: root.dropped()
    }

    OpenedPart {
        asked: root.where !== "" && !SessionManager.locked
        file: Qt.resolvedUrl("ScreenCheckWindow.qml")
        given: ({ check: root })
    }
}
