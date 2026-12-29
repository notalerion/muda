// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Game controllers: the list, and a test of the chosen one
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var game: root.services?.gamepads ?? null
    readonly property var pads: root.game?.pads ?? []
    readonly property var pad: root.game?.pad ?? null
    readonly property var now: root.game?.now ?? null
    readonly property var down: root.now?.down ?? []
    // What is written on the four buttons
    readonly property var letters: ({
            playstation: { north: "△", east: "○", south: "✕", west: "□" },
            nintendo: { north: "X", east: "A", south: "B", west: "Y" }
        })[root.pad?.make ?? ""] ?? { north: "Y", east: "B", south: "A", west: "X" }
    property var held: null

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function takeFirst(): void {
        if (root.pads.length > 0 && !root.pad)
            root.game.watch(root.pads[0].id);
    }

    onGameChanged: {
        if (root.game && !root.held) {
            root.held = root.game;
            root.held.shown = "";
            root.held.hold(true);
            root.takeFirst();
        }
    }
    onPadsChanged: root.takeFirst()
    Component.onDestruction: {
        root.held?.rest();
        root.held?.hold(false);
    }

    Group {
        kit: root.kit
        title: root.tr("Controllers")

        Line {
            kit: root.kit
            visible: root.pads.length === 0
            title: root.tr("No controller found")
            sub: root.tr("Plug one in, or connect it under Bluetooth.")
        }
        Repeater {
            model: root.pads

            Line {
                id: row

                required property var modelData

                kit: root.kit
                icon: "games"
                title: row.modelData.name
                sub: row.modelData.usable ? (({ usb: "USB", bluetooth: "Bluetooth" })[row.modelData.bus] ?? "") : root.tr("This account may not read the controller.")
                value: row.modelData.battery < 0 ? "" : row.modelData.battery + "%"
                actions: [
                    ...(root.pads.length > 1 ? [{ text: root.tr("Test"), off: root.game?.shown === row.modelData.id, run: () => root.game.watch(row.modelData.id) }] : []),
                    ...(row.modelData.rumble ? [{ text: root.tr("Vibrate"), off: root.game?.shaking, run: () => root.game.shake(row.modelData.id) }] : [])
                ]
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.pad !== null
        title: root.tr("Test")

        Item {
            x: 18
            width: parent.width - 36
            height: 342

            Row {
                y: 12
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
                y: 196
                spacing: 24

                Cross {
                    visible: root.pad?.hat ?? false
                    keys: ({ north: "up", east: "right", south: "down", west: "left" })
                    words: ({ north: "↑", east: "→", south: "↓", west: "←" })
                }
                Cross {
                    visible: root.pad?.buttons.includes("south") ?? false
                    keys: ({ north: "north", east: "east", south: "south", west: "west" })
                    words: root.letters
                }
                Flow {
                    width: 260
                    spacing: 8

                    Repeater {
                        model: [["l1", "L1"], ["r1", "R1"], ["l2", "L2"], ["r2", "R2"], ["select", root.tr("Select")], ["start", root.tr("Start")], ["home", root.tr("Home")], ["l3", "L3"], ["r3", "R3"]].filter(b => root.pad?.buttons.includes(b[0]))

                        Key {
                            required property var modelData

                            name: modelData[1]
                            lit: root.down.includes(modelData[0])
                        }
                    }
                    Repeater {
                        model: root.pad?.more ?? 0

                        Key {
                            required property int index

                            name: String(index + 1)
                            lit: root.down.includes(`+${index + 1}`)
                        }
                    }
                }
            }
        }
    }

    Line {
        kit: root.kit
        visible: (root.game?.error ?? "") !== ""
        bad: true
        title: root.tr("That did not work")
        sub: root.game?.error ?? ""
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
                color: stick.pressed ? (root.kit?.fg ?? "#ffffff") : (root.kit?.accent ?? "#d71921")
            }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            soft: true
            text: stick.name
        }
    }

    component Trigger: Column {
        id: trigger

        property string name
        property real level: 0

        spacing: 8

        Label {
            soft: true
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
                color: root.kit?.accent ?? "#d71921"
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
        radius: Math.min(width, height) / 2
        color: key.lit ? (root.kit?.accent ?? "#d71921") : "transparent"
        border.width: 1
        border.color: key.lit ? color : (root.kit?.switchOffBorder ?? "#9e9e9e")

        Label {
            id: word

            anchors.centerIn: parent
            text: key.name
            color: (key.lit ? root.kit?.accentFg : root.kit?.fg) ?? "#ffffff"
        }
    }

    component Label: Text {
        property bool soft: false

        textFormat: Text.PlainText
        color: (soft ? root.kit?.subfg : root.kit?.fg) ?? "#f2f2f2"
        font.family: root.kit?.monoFont ?? "Space Mono"
        font.pixelSize: 12
    }
}
