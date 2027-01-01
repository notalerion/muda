// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

FloatingWindow {
    id: root

    readonly property var again: SettingsKit.services?.openAgain ?? null

    title: Tr.tr("Open again")
    color: Look.windowBg
    implicitWidth: 480
    implicitHeight: 220
    minimumSize: Qt.size(480, 220)
    maximumSize: Qt.size(480, 220)
    onVisibleChanged: {
        if (!visible)
            root.again.answer(false);
    }

    Column {
        x: 28
        y: 24
        width: 424
        spacing: 10

        LookText {
            width: parent.width
            text: Tr.tr("Open again what was open?")
            font.family: Look.titleFont
            font.pixelSize: 22
        }
        LookText {
            width: parent.width
            soft: true
            maximumLineCount: 3
            elide: Text.ElideRight
            text: [...new Set((root.again?.before ?? []).map(w => w.class.split(".").pop()))].join(", ")
        }
    }
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 8

        LookButton {
            text: Tr.tr("No")
            onClicked: root.again.answer(false)
        }
        LookButton {
            text: Tr.tr("Open")
            primary: true
            onClicked: root.again.answer(true)
        }
    }
}
