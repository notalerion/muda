// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Game controllers: the list, and a test of the chosen one
Page {
    id: root

    readonly property var game: root.services?.gamepads ?? null
    readonly property var pads: root.game?.pads ?? []
    readonly property var pad: root.game?.pad ?? null
    readonly property var now: root.game?.now ?? null
    readonly property var down: root.game?.down ?? []
    property var held: null

    onGameChanged: {
        if (root.game && !root.held) {
            root.held = root.game;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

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
        Row {
            y: 36
            spacing: 24

            Stick {
                visible: root.pad?.sticks[0] ?? false
                name: root.tr("Left stick")
                at: root.now?.left ?? []
                pressed: root.down.includes("l3")
            }
            Stick {
                visible: root.pad?.sticks[1] ?? false
                name: root.tr("Right stick")
                at: root.now?.right ?? []
                pressed: root.down.includes("r3")
            }
            Column {
                visible: root.pad?.triggers ?? false
                spacing: 8

                Trigger {
                    name: root.tr("Left trigger")
                    level: root.now?.triggers[0] ?? 0
                }
                Trigger {
                    name: root.tr("Right trigger")
                    level: root.now?.triggers[1] ?? 0
                }
            }
        }
        Row {
            y: 204
            spacing: 24

            Cross {
                visible: root.pad?.hat ?? false
                keys: ({ north: "up", east: "right", south: "down", west: "left" })
                words: ({ north: "↑", east: "→", south: "↓", west: "←" })
            }
            Cross {
                visible: root.pad?.buttons.includes("south") ?? false
                keys: ({ north: "north", east: "east", south: "south", west: "west" })
                words: root.game?.letters ?? ({})
            }
            Flow {
                width: 260
                spacing: 8

                Repeater {
                    model: root.game?.keys ?? []

                    Key {
                        required property var modelData

                        name: modelData.name
                        lit: root.down.includes(modelData.key)
                    }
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

    component Stick: Column {
        id: stick

        property string name
        property var at: []
        property bool pressed: false

        spacing: 8

        Rectangle {
            width: 120
            height: 120
            radius: 60
            color: "transparent"
            border.width: 1
            border.color: root.kit?.switchOffBorder ?? "#9e9e9e"

            Rectangle {
                x: 60 + 48 * (stick.at[0] ?? 0) - width / 2
                y: 60 + 48 * (stick.at[1] ?? 0) - height / 2
                width: 24
                height: 24
                radius: 12
                color: stick.pressed ? (root.kit?.fg ?? "#ffffff") : (root.kit?.accent ?? "#4cc2ff")
            }
        }
        Label {
            page: root
            anchors.horizontalCenter: parent.horizontalCenter
            soft: true
            font.pixelSize: 12
            text: stick.name
        }
    }

    component Trigger: Column {
        id: trigger

        property string name
        property real level: 0

        spacing: 8

        Label {
            page: root
            soft: true
            font.pixelSize: 12
            text: trigger.name
        }
        Rectangle {
            width: 160
            height: 8
            radius: 4
            color: root.kit?.trackBg ?? "#545454"

            Rectangle {
                width: parent.width * trigger.level
                height: 8
                radius: 4
                color: root.kit?.accent ?? "#4cc2ff"
            }
        }
    }

    // Four buttons around a middle
    component Cross: Item {
        id: cross

        property var keys: ({})
        property var words: ({})

        width: 120
        height: 120

        Repeater {
            model: [["north", 40, 0], ["east", 80, 40], ["south", 40, 80], ["west", 0, 40]]

            Key {
                required property var modelData

                x: modelData[1]
                y: modelData[2]
                width: 40
                height: 40
                radius: 20
                name: cross.words[modelData[0]]
                lit: root.down.includes(cross.keys[modelData[0]])
            }
        }
    }

    component Key: Rectangle {
        id: key

        property string name
        property bool lit: false

        width: Math.max(40, word.implicitWidth + 20)
        height: 32
        radius: 4
        color: key.lit ? (root.kit?.accent ?? "#4cc2ff") : "transparent"
        border.width: 1
        border.color: key.lit ? color : (root.kit?.switchOffBorder ?? "#9e9e9e")

        Label {
            id: word

            anchors.centerIn: parent
            page: root
            text: key.name
            color: (key.lit ? root.kit?.accentFg : root.kit?.fg) ?? "#ffffff"
        }
    }
}
