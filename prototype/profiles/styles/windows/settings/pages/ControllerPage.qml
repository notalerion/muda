// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Game controllers: the list, and a test of the chosen one
Page {
    id: root

    readonly property var game: test.game
    readonly property var pads: test.pads
    readonly property var pad: test.pad

    Label {
        page: root
        visible: root.pads.length === 0
        width: root.width
        wrapMode: Text.Wrap
        soft: true
        text: root.tr("No controller found. Plug one in, or add it under Bluetooth & devices.")
    }

    Repeater {
        model: root.pads

        AppRow {
            id: row

            required property var modelData

            page: root
            leads: root.pads.length > 1
            picture: root.devicePicture("gamepad", "gamepad")
            title: row.modelData.name
            sub: ({ usb: "USB", bluetooth: root.tr("Bluetooth") })[row.modelData.bus] ?? ""
            value: row.modelData.battery < 0 ? "" : row.modelData.charging ? root.tr("%1% (charging)").arg(row.modelData.battery) : root.tr("Battery: %1%").arg(row.modelData.battery)
            onOpened: root.game.watch(row.modelData.id)

            PushButton {
                page: root
                visible: root.pads.length > 1
                primary: root.game?.shown === row.modelData.id
                text: root.tr("Test")
                onClicked: root.game.watch(row.modelData.id)
            }
        }
    }

    Heading {
        page: root
        visible: root.pad !== null
        text: root.tr("Test")
    }
    Card {
        page: root
        visible: root.pad !== null

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            soft: true
            text: root.pad?.usable === false ? root.tr("This account may not read the controller.") : root.tr("Move the sticks and press the buttons: each one lights up here.")
        }
        PadTest {
            id: test

            y: 36
            services: root.services
            tr: text => root.tr(text)
            nameFont: Qt.font({ family: root.kit?.fontFamily ?? "Noto Sans", pixelSize: 12 })
            keyFont: Qt.font({ family: root.kit?.fontFamily ?? "Noto Sans", pixelSize: 14 })
            fg: root.kit?.fg ?? "#ffffff"
            soft: root.kit?.subfg ?? "#ffffff"
            accent: root.kit?.accent ?? "#4cc2ff"
            lit: test.accent
            litInk: root.kit?.accentFg ?? "#ffffff"
            line: root.kit?.switchOffBorder ?? "#9e9e9e"
            keyRadius: 4
            gauge: Rectangle {
                id: track

                property real level: 0

                width: 160
                height: 8
                radius: 4
                color: root.kit?.trackBg ?? "#545454"

                Rectangle {
                    width: parent.width * track.level
                    height: 8
                    radius: 4
                    color: root.kit?.accent ?? "#4cc2ff"
                }
            }
        }
    }
    AppRow {
        page: root
        bare: true
        visible: root.pad !== null
        title: root.tr("Vibration")
        sub: root.pad?.rumble ? root.tr("First the strong motor, then the weak one") : root.tr("This controller has none, or its driver does not offer it")

        PushButton {
            page: root
            enabled: Boolean(root.pad?.rumble) && !root.game?.shaking
            text: root.tr("Test")
            onClicked: {
                if (enabled)
                    root.game.shake(root.pad.id);
            }
        }
    }
    ErrorLabel {
        page: root
        text: root.game?.error ?? ""
    }
}
