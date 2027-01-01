// SPDX-License-Identifier: GPL-3.0-or-later
// What NoticeFlash.qml shows, on a screen and on the lock. It says that something came, never what
import QtQuick
import qs.services

Loader {
    active: NoticeFlash.showing

    sourceComponent: Item {
        id: sheet

        readonly property bool whole: NoticeFlash.how === "whole"
        readonly property int band: Math.max(12, Math.round(Math.min(sheet.width, sheet.height) * 0.025))

        opacity: NoticeFlash.level * (sheet.whole ? 0.45 : 0.95)

        Rectangle {
            anchors.fill: parent
            color: sheet.whole ? NoticeFlash.colour : "transparent"
            border.width: sheet.whole ? 0 : sheet.band
            border.color: NoticeFlash.colour
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: sheet.band
            visible: !sheet.whole
            color: "transparent"
            border.width: 2
            border.color: "#a0000000"
        }
    }
}
