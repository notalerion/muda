// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/TimeButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

BarButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    readonly property bool isDnd: Boolean(root.services.notifications.dnd)
    readonly property int unreadCount: Number(root.services.notifications.count ?? 0)

    // Windows writes the year in full
    readonly property string dateText: {
        const locale = Qt.locale(root.services.i18n.locale);
        return locale.toString(root.services.clock.date, locale.dateFormat(Locale.ShortFormat).replace(/\byy\b/, "yyyy"));
    }

    readonly property bool seconds: Boolean(root.services.taskbar.get("seconds"))

    // Wakes up every second only when asked for
    SystemClock {
        id: secondClock

        enabled: root.seconds
        precision: SystemClock.Seconds
    }

    leftPadding: 8
    rightPadding: 8
    checked: root.openSlot === "notifications"

    onClicked: root.bus.toggle("notifications", root.screenName)

    contentItem: Item {
        implicitHeight: contentRow.implicitHeight
        implicitWidth: contentRow.implicitWidth

        Row {
            id: contentRow

            anchors.centerIn: parent
            spacing: 8

            Column {
                anchors.verticalCenter: parent.verticalCenter

                WText {
                    anchors.right: parent.right
                    height: 16
                    text: root.services.clock.timeText + (root.seconds ? Qt.formatTime(secondClock.date, ":ss") : "")
                }

                WText {
                    anchors.right: parent.right
                    height: 16
                    text: root.dateText
                }
            }

            // Filled in the accent colour while something is unread
            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 16
                icon: root.isDnd ? "alert-snooze" : "alert"
                filled: root.unreadCount > 0
                color: filled ? Looks.colors.accentText : Looks.colors.fg
            }
        }
    }

    altAction: () => contextMenu.toggle()

    BarMenu {
        id: contextMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: [
            {
                text: root.services.i18n.tr("Adjust date and time"),
                action: () => root.services.session.openSettings("time")
            },
            {
                text: root.services.i18n.tr("Notification settings"),
                action: () => root.services.session.openSettings("notifications")
            }
        ]
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !contextMenu.active
        text: root.shouldShowTooltip ? Qt.locale(root.services.i18n.locale).toString(root.services.clock.date, "dddd, MMMM d, yyyy") : ""
    }
}
