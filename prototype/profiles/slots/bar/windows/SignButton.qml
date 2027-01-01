// SPDX-License-Identifier: GPL-3.0-or-later
// From: AwakeButton.qml. One sign of qs.pieces WatchSigns
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

BarButton {
    id: root

    required property var modelData
    readonly property var sign: root.modelData
    readonly property var power: root.services.power
    readonly property bool isSwitch: ["pointer", "screen"].includes(root.sign.kind)
    readonly property var pictures: ({
            camera: "camera", microphone: "mic", talks: "mic-filled", unheard: "mic-off",
            awake: "drink-coffee-filled", sleep: "weather-moon", off: "power", focus: "timer", break: "drink-coffee",
            pointer: "cursor", screen: "keyboard"
        })
    readonly property var powerRow: ({ text: root.tr("Power settings"), action: () => root.services.session.openSettings("power") })
    readonly property var menus: ({
            awake: [
                root.time(30, "30 minutes"),
                root.time(60, "1 hour"),
                root.time(120, "2 hours"),
                root.time(0, "Until I turn it off"),
                { type: "separator" },
                { text: root.tr("Keep the screen on"), checkable: true, checked: root.power.awakeScreen, action: () => root.power.setAwake("screen", !root.power.awakeScreen) },
                root.powerRow,
                { type: "separator" },
                { text: root.tr("Off"), action: () => root.sign.press() }
            ],
            later: [root.powerRow, { type: "separator" }, { text: root.tr("Off"), action: () => root.sign.press() }]
        })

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

    visible: root.bar.mainBar && root.sign.on
    implicitWidth: Math.max(32, row.implicitWidth + 12)
    leftPadding: 6
    rightPadding: 6
    slot: root.sign.slot
    checked: root.menu.active || root.isSwitch && !root.sign.idle
    tipAllowed: !root.isSwitch || root.sign.idle
    tip: root.sign.tip
    rows: root.menus[root.sign.kind] ?? []
    press: root.sign.kind === "awake" ? () => root.menu.toggle() : root.sign.press ?? (() => root.bus.toggle(root.slot, root.screenName))

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: root.pictures[root.sign.picture]
                implicitSize: 16
                monochrome: true
                genuine: ["camera", "microphone", "pointer", "screen"].includes(root.sign.kind)
                color: root.sign.picture === "talks" ? Looks.colors.accent : root.fg
            }

            WText {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: root.sign.label
                color: root.fg
            }
        }
    }
}
