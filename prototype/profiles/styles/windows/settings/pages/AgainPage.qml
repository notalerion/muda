// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell

Page {
    id: root

    // One body for every style
    Loader {
        width: parent.width
        source: `file://${Quickshell.shellPath("modules/extras/AgainBody.qml")}`
    }
}
