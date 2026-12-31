// SPDX-License-Identifier: GPL-3.0-or-later
// From: AwakeButton.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

BarButton {
    id: root

    readonly property var notifs: root.services.notifications

    leftPadding: 6
    rightPadding: 6
    slot: "notifications"
    checked: false
    tip: root.services.i18n.tr(root.notifs.onBreak ? "Break" : "Focus session")

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: root.notifs.onBreak ? "drink-coffee" : "timer"
                implicitSize: 16
                monochrome: true
                color: root.fg
            }

            WText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.notifs.focusText
                color: root.fg
            }
        }
    }
}
