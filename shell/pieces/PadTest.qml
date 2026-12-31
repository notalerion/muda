// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/ControllerPage.qml of windows and nothing, where each had its own
// The test of a game controller: sticks, triggers and buttons as they are pressed. The style gives colours, letters and the
// gauge of a trigger (an item with `level`, 0 to 1). It watches the controllers as long as it lives.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property var services
    required property var tr
    required property Component gauge
    required property font nameFont
    required property font keyFont
    required property color fg
    required property color soft
    required property color accent
    required property color lit
    required property color litInk
    property color face: "transparent"
    property color line: "transparent"
    property int keyRadius: 16
    property int lowerY: 168

    readonly property var game: root.services?.gamepads ?? null
    readonly property var pads: root.game?.pads ?? []
    readonly property var pad: root.game?.pad ?? null
    readonly property var now: root.game?.now ?? null
    readonly property var down: root.game?.down ?? []
    property var held: null

    implicitWidth: childrenRect.width
    implicitHeight: childrenRect.height

    onGameChanged: {
        if (root.game && !root.held) {
            root.held = root.game;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Row {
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
        y: root.lowerY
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

    component Name: Text {
        color: root.soft
        font: root.nameFont
        textFormat: Text.PlainText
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
            color: root.face
            border.width: root.line.a > 0 ? 1 : 0
            border.color: root.line

            Rectangle {
                x: 60 + 48 * (stick.at[0] ?? 0) - width / 2
                y: 60 + 48 * (stick.at[1] ?? 0) - height / 2
                width: 24
                height: 24
                radius: 12
                color: stick.pressed ? root.fg : root.accent
            }
        }
        Name {
            anchors.horizontalCenter: parent.horizontalCenter
            text: stick.name
        }
    }

    component Trigger: Column {
        id: trigger

        property string name
        property real level: 0

        spacing: 8

        Name {
            text: trigger.name
        }
        Loader {
            sourceComponent: root.gauge
            onLoaded: item.level = Qt.binding(() => trigger.level)
        }
    }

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
                name: cross.words[modelData[0]] ?? ""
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
        radius: root.keyRadius
        color: key.lit ? root.lit : root.face
        border.width: root.line.a > 0 ? 1 : 0
        border.color: key.lit ? root.lit : root.line

        Text {
            id: word

            anchors.centerIn: parent
            text: key.name
            color: key.lit ? root.litInk : root.fg
            font: root.keyFont
            textFormat: Text.PlainText
        }
    }
}
