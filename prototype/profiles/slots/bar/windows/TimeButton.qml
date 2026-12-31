// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/TimeButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"
import "../menu.js" as Menu

BarButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    readonly property bool isDnd: Boolean(root.services.notifications.dnd)
    readonly property int unreadCount: Number(root.services.notifications.count ?? 0)

    readonly property var uiLocale: Qt.locale(root.services.i18n.locale)
    readonly property bool seconds: Boolean(root.options?.get("seconds"))
    readonly property date now: root.seconds ? secondClock.date : root.services.clock.date
    readonly property string timeText: root.options?.timeText(root.now, root.seconds) ?? root.services.clock.timeText
    readonly property string dateText: root.options?.dateText(root.services.clock.date, root.uiLocale) ?? ""
    readonly property bool oneLine: root.options?.get("clockLines") === "one"
    readonly property string zone: root.options?.get("secondZone") ?? ""
    readonly property int hours: root.services.clock.hours

    onHoursChanged: root.options?.readZone()
    onZoneChanged: root.options?.readZone()

    // Wakes up every second only when asked for
    SystemClock {
        id: secondClock

        enabled: root.seconds
        precision: SystemClock.Seconds
    }

    leftPadding: 8
    rightPadding: 8
    checked: root.openSlot === "notifications"

    onHoveredChanged: root.bus.emit("slot.soon", root.screenName, { slot: "notifications", soon: root.hovered })
    onClicked: root.bus.toggle("notifications", root.screenName)

    contentItem: Item {
        implicitHeight: contentRow.implicitHeight
        implicitWidth: contentRow.implicitWidth

        Row {
            id: contentRow

            anchors.centerIn: parent
            spacing: 8

            // The second clock, with the name of its place
            Column {
                visible: root.zone !== ""
                anchors.verticalCenter: parent.verticalCenter

                WText {
                    anchors.right: parent.right
                    height: 16
                    color: root.fg
                    text: root.zone !== "" ? root.options.timeText(root.options.zoneDate(root.services.clock.date), false) : ""
                }

                WText {
                    anchors.right: parent.right
                    height: 16
                    visible: !root.oneLine
                    color: root.subfg
                    text: root.options?.zoneName ?? ""
                }
            }

            Grid {
                anchors.verticalCenter: parent.verticalCenter
                columns: root.oneLine ? 2 : 1
                columnSpacing: 8
                horizontalItemAlignment: Grid.AlignRight

                WText {
                    height: 16
                    color: root.fg
                    text: root.timeText
                }

                WText {
                    height: 16
                    visible: text !== ""
                    color: root.fg
                    text: root.dateText
                }
            }

            // Filled in the accent colour while something is unread
            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.options?.get("bell") !== false
                implicitSize: 16
                icon: root.isDnd ? "alert-snooze" : "alert"
                filled: root.unreadCount > 0
                color: !filled ? root.fg : root.dark === Looks.dark ? Looks.colors.accentText : root.dark ? Qt.lighter(Looks.accentBase, 1.6) : Qt.darker(Looks.accentBase, 1.3)
            }
        }
    }

    altAction: () => contextMenu.toggle()

    BarMenu {
        id: contextMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: Menu.items("clock", root.services, root.screenName, null)
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active
        text: root.shouldShowTooltip ? Qt.locale(root.services.i18n.locale).toString(root.services.clock.date, root.uiLocale.name === "en_US" ? "dddd, MMMM d, yyyy" : "dddd, d MMMM yyyy") : ""
    }
}
