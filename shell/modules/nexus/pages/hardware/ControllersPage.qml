// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// Game controllers: the list, and a test of the chosen one
PageBase {
    id: root

    readonly property var game: SettingsKit.services?.gamepads ?? null
    readonly property var pads: root.game?.pads ?? []
    readonly property var pad: root.game?.pad ?? null
    readonly property var now: root.game?.now ?? null
    readonly property var down: root.now?.down ?? []
    // What is written on the four buttons
    readonly property var letters: ({
            playstation: { north: "△", east: "○", south: "✕", west: "□" },
            nintendo: { north: "X", east: "A", south: "B", west: "Y" }
        })[root.pad?.make ?? ""] ?? ({ north: "Y", east: "B", south: "A", west: "X" })

    function takeFirst(): void {
        if (root.pads.length > 0 && !root.pad)
            root.game.watch(root.pads[0].id);
    }

    onPadsChanged: root.takeFirst()

    title: Tr.tr("Game controllers")
    isSubPage: true
    Component.onCompleted: {
        if (!root.game)
            return;
        root.game.shown = "";
        root.game.hold(true);
        root.takeFirst();
    }
    Component.onDestruction: {
        root.game?.rest();
        root.game?.hold(false);
    }

    component Key: StyledRect {
        id: key

        property string name
        property bool lit: false

        implicitWidth: Math.max(implicitHeight, word.implicitWidth + Tokens.padding.large * 2)
        implicitHeight: 40
        radius: Tokens.rounding.full
        color: key.lit ? Colours.palette.primary : Colours.palette.secondaryContainer

        StyledText {
            id: word

            anchors.centerIn: parent
            text: key.name
            color: key.lit ? Colours.palette.onPrimary : Colours.palette.onSecondaryContainer
        }
    }

    // Four buttons around a middle
    component Cross: Item {
        id: cross

        property var keys: ({})
        property var words: ({})

        implicitWidth: 120
        implicitHeight: 120

        Repeater {
            model: [["north", 40, 0], ["east", 80, 40], ["south", 40, 80], ["west", 0, 40]]

            Key {
                required property var modelData

                x: modelData[1]
                y: modelData[2]
                width: 40
                height: 40
                name: cross.words[modelData[0]]
                lit: root.down.includes(cross.keys[modelData[0]])
            }
        }
    }

    component Stick: StyledRect {
        id: stick

        property var at: []
        property bool pressed: false

        implicitWidth: 120
        implicitHeight: 120
        radius: Tokens.rounding.full
        color: Colours.palette.secondaryContainer

        Rectangle {
            x: 60 + 44 * (stick.at[0] ?? 0) - width / 2
            y: 60 + 44 * (stick.at[1] ?? 0) - height / 2
            width: 28
            height: 28
            radius: 14
            color: stick.pressed ? Colours.palette.tertiary : Colours.palette.primary
        }
    }

    component Trigger: ColumnLayout {
        id: trigger

        property string name
        property real level: 0

        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        StyledText {
            text: trigger.name
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.label.small
        }

        StyledProgressBar {
            Layout.fillWidth: true
            implicitHeight: Tokens.padding.medium
            value: trigger.level
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        InfoRow {
            visible: root.pads.length === 0
            first: true
            last: true
            label: Tr.tr("No controller found")
            subtext: Tr.tr("Plug one in, or pair it under Connected devices")
            value: ""
        }

        Repeater {
            model: root.pads

            RowButton {
                id: row

                required property var modelData
                required property int index

                first: row.index === 0
                last: row.index === root.pads.length - 1
                icon: "sports_esports"
                text: row.modelData.name
                subtext: [({ usb: "USB", bluetooth: "Bluetooth" })[row.modelData.bus] ?? "", row.modelData.battery < 0 ? "" : row.modelData.charging ? Tr.tr("%1% (charging)").arg(row.modelData.battery) : Tr.tr("Battery: %1%").arg(row.modelData.battery)].filter(Boolean).join(" • ")
                trailingIcon: root.pads.length > 1 && root.game.shown === row.modelData.id ? "check" : ""
                onClicked: root.game.watch(row.modelData.id)
            }
        }

        SectionHeader {
            visible: root.pad !== null
            text: Tr.tr("Test")
        }

        ConnectedRect {
            Layout.fillWidth: true
            visible: root.pad !== null
            first: true
            implicitHeight: test.implicitHeight + Tokens.padding.extraLarge * 2

            ColumnLayout {
                id: test

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.padding.extraLarge
                spacing: Tokens.spacing.large

                StyledText {
                    Layout.fillWidth: true
                    text: root.pad?.usable === false ? Tr.tr("This account may not read the controller.") : Tr.tr("Move the sticks and press the buttons: each one lights up here.")
                    color: Colours.palette.onSurfaceVariant
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Tokens.spacing.large

                    Cross {
                        visible: root.pad?.hat ?? false
                        keys: ({ north: "up", east: "right", south: "down", west: "left" })
                        words: ({ north: "↑", east: "→", south: "↓", west: "←" })
                    }

                    Stick {
                        visible: root.pad?.sticks[0] ?? false
                        at: root.now?.left ?? []
                        pressed: root.down.includes("l3")
                    }

                    Stick {
                        visible: root.pad?.sticks[1] ?? false
                        at: root.now?.right ?? []
                        pressed: root.down.includes("r3")
                    }

                    Cross {
                        visible: root.pad?.buttons.includes("south") ?? false
                        keys: ({ north: "north", east: "east", south: "south", west: "west" })
                        words: root.letters
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.pad?.triggers ?? false
                    spacing: Tokens.spacing.large

                    Trigger {
                        name: Tr.tr("Left trigger")
                        level: root.now?.triggers[0] ?? 0
                    }

                    Trigger {
                        name: Tr.tr("Right trigger")
                        level: root.now?.triggers[1] ?? 0
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Repeater {
                        model: [["l1", "L1"], ["r1", "R1"], ["l2", "L2"], ["r2", "R2"], ["l3", "L3"], ["r3", "R3"], ["select", Tr.tr("Select")], ["start", Tr.tr("Start")], ["home", Tr.tr("Home")]].filter(b => root.pad?.buttons.includes(b[0]))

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

        RowButton {
            visible: root.pad !== null
            last: true
            icon: "vibration"
            text: Tr.tr("Test the vibration")
            subtext: root.pad?.rumble ? Tr.tr("First the strong motor, then the weak one") : Tr.tr("This controller has none, or its driver does not offer it")
            disabled: !root.pad?.rumble || root.game.shaking
            onClicked: root.game.shake(root.pad.id)
        }

        NoteText {
            bad: true
            text: root.game?.error ?? ""
        }
    }
}
