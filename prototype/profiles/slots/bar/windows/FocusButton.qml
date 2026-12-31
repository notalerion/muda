// SPDX-License-Identifier: GPL-3.0-or-later
// From: AwakeButton.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

BarButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true

    readonly property var notifs: root.services.notifications

    leftPadding: 6
    rightPadding: 6
    onClicked: root.bus.toggle("notifications", root.screenName)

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

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip
        text: root.services.i18n.tr(root.notifs.onBreak ? "Break" : "Focus session")
    }
}
