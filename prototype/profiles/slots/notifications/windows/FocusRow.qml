// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

// Under the calendar: how long to focus, and the button that starts it. While it runs: what is left
FooterRectangle {
    id: root

    required property var services
    property int minutes: 30

    readonly property var notifs: root.services?.notifications ?? null
    readonly property real until: Number(root.notifs?.focusUntil) || 0
    readonly property bool running: root.until > 0
    readonly property int minutesLeft: Math.max(1, Math.ceil((root.until - clock.date.getTime()) / 60000))

    // Five minutes at a time up to half an hour, then fifteen, as in Windows
    function change(up: bool): void {
        const step = root.minutes > 30 || (up && root.minutes === 30) ? 15 : 5;
        root.minutes = Math.max(5, Math.min(240, root.minutes + (up ? step : -step)));
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    implicitHeight: 53

    SystemClock {
        id: clock

        enabled: root.running
        precision: SystemClock.Seconds
    }

    SmallBorderedIconButton {
        id: less

        x: 17
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.running
        enabled: root.minutes > 5
        iconName: "subtract"
        Accessible.name: root.tr("Less time")
        onClicked: root.change(false)
    }

    Row {
        x: root.running ? 17 : less.x + less.width + (more.x - less.x - less.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        WText {
            text: String(root.running ? root.minutesLeft : root.minutes)
            font.pixelSize: Looks.font.pixelSize.large
            font.weight: Looks.font.weight.strong
        }

        WText {
            text: root.running ? root.tr("mins left") : root.tr("mins")
            font.pixelSize: Looks.font.pixelSize.large
            color: Looks.colors.subfg
        }
    }

    SmallBorderedIconButton {
        id: more

        x: 131
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.running
        enabled: root.minutes < 240
        iconName: "add"
        Accessible.name: root.tr("More time")
        onClicked: root.change(true)
    }

    SmallBorderedIconAndTextButton {
        anchors {
            right: parent.right
            rightMargin: 17
            verticalCenter: parent.verticalCenter
        }
        iconName: root.running ? "stop" : "play"
        text: root.running ? root.tr("End session") : root.tr("Focus")
        onClicked: root.running ? root.notifs.endFocus() : root.notifs.startFocus(root.minutes)
    }
}
