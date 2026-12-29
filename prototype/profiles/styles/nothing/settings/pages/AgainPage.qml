// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    // One body for every style
    Loader {
        width: root.width
        source: `file://${Quickshell.shellPath("modules/extras/AgainBody.qml")}`
    }
}
