// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../.." as Style

// Time and date in large at the left, the zone at the right: the top of Time & language
Item {
    id: root

    property var page: null
    readonly property var lang: root.page?.services?.timelang ?? null
    readonly property var words: Qt.locale(root.page?.services?.i18n?.locale ?? "")
    readonly property date now: root.page?.services?.clock?.date ?? new Date()

    width: root.page?.width ?? 0
    height: 96

    Column {
        anchors.verticalCenter: parent.verticalCenter

        Label {
            page: root.page
            text: root.page?.services?.taskbar?.timeText(root.now, false) ?? Qt.formatTime(root.now, "HH:mm")
            font.pixelSize: 40
            font.weight: Font.DemiBold
        }
        Label {
            page: root.page
            text: root.now.toLocaleDateString(root.words, Locale.LongFormat)
        }
    }
    Column {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.page?.narrow && zone.text !== ""
        spacing: 2

        Label {
            page: root.page
            text: root.page?.tr("Time zone") ?? ""
        }
        Label {
            id: zone

            page: root.page
            soft: true
            font.pixelSize: Style.Looks.text(12)
            text: root.lang?.clock.zone ? root.lang.zones.find(z => z.id === root.lang.clock.zone)?.text ?? root.lang.zoneName(root.lang.clock.zone) : ""
        }
    }
}
