// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Item {
    id: root

    property var look: null
    property var skin: ({})
    property var shown: ({})
    property url source
    property size room

    signal failed

    Facts {
        anchors.centerIn: parent
        width: parent.width - 48
        look: root.look
        shown: root.shown
        note: root.shown.type === "gone" ? tr("This file is no longer here") : ""
    }
}
