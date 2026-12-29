// SPDX-License-Identifier: GPL-3.0-or-later
// While the machine is kept awake: a cup and the time that is left. A click opens the times
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

BarButton {
    id: root

    required property var services
    property bool barAtBottom: true

    readonly property var power: root.services.power

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function time(minutes: int, text: string): var {
        return {
            text: root.tr(text),
            checkable: true,
            checked: minutes === 0 && root.power.awakeByHand && root.power.awakeUntil === 0,
            action: () => root.power.keepAwake(minutes)
        };
    }

    leftPadding: 6
    rightPadding: 6
    checked: menu.active
    onClicked: menu.toggle()
    altAction: () => menu.toggle()

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "drink-coffee-filled"
                implicitSize: 16
                monochrome: true
                color: root.fg
            }

            WText {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: root.power.awakeLeft
                color: root.fg
            }
        }
    }

    BarMenu {
        id: menu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: [
            root.time(30, "30 minutes"),
            root.time(60, "1 hour"),
            root.time(120, "2 hours"),
            root.time(0, "Until I turn it off"),
            { type: "separator" },
            { text: root.tr("Keep the screen on"), checkable: true, checked: root.power.awakeScreen, action: () => root.power.setAwake("screen", !root.power.awakeScreen) },
            { text: root.tr("Power settings"), action: () => root.services.session.openSettings("power") },
            { type: "separator" },
            { text: root.tr("Off"), action: () => root.power.keepAwake(-1) }
        ]
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !menu.active
        text: root.power.awakeProgram !== "" && !root.power.awakeByHand ? root.tr("Awake while %1 runs").arg(root.power.awakeProgram) : root.power.awakeUntil > 0 ? root.tr("Awake until %1").arg(new Date(root.power.awakeUntil).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) : root.tr("Awake until you turn it off")
    }
}
