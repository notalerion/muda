// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Properties of one sound device
Page {
    id: root

    readonly property var audio: root.services?.audio ?? null
    readonly property var sound: root.services?.sound ?? null
    readonly property string shown: root.sound?.shown ?? ""
    readonly property var fact: root.sound?.device(root.shown) ?? null
    readonly property var output: (root.audio?.sinks ?? []).find(d => d.id === root.shown) ?? null
    readonly property var device: root.output ?? (root.audio?.sources ?? []).find(d => d.id === root.shown) ?? null
    property var held: null

    onSoundChanged: {
        if (root.sound && !root.held) {
            root.held = root.sound;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Label {
        page: root
        visible: root.device === null
        soft: true
        text: root.tr("This device is not connected or not allowed.")
    }

    Column {
        width: root.width
        visible: root.device !== null
        spacing: 4

        Item {
            width: root.width
            height: 80

            Image {
                width: 64
                height: 64
                sourceSize: Qt.size(128, 128)
                source: root.device ? root.devicePicture(`${root.shown} ${root.device.name}`, root.output ? "speaker" : "microphone") : ""
                fillMode: Image.PreserveAspectFit
            }
            Column {
                x: 80
                y: 32 - height / 2
                width: parent.width - x
                spacing: 4

                Label {
                    page: root
                    width: parent.width
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                    text: root.device?.name ?? ""
                }
                Label {
                    page: root
                    width: parent.width
                    soft: true
                    text: root.fact?.cardName ?? ""
                }
            }
        }

        Heading {
            page: root
            topPadding: 0
            text: root.tr("General")
        }
        AppRow {
            page: root
            bare: true
            title: root.tr("Audio")
            sub: root.tr("Allow apps to use this device. All outputs or inputs of the same sound card go together")
            visible: (root.fact?.card ?? "") !== ""

            PushButton {
                page: root
                text: root.tr("Don't allow")
                onClicked: root.sound.allow(root.fact.card, root.fact.kind, false)
            }
        }
        AppRow {
            page: root
            bare: true
            title: root.output ? root.tr("Set as default sound device") : root.tr("Set as default microphone")

            Label {
                page: root
                anchors.verticalCenter: parent.verticalCenter
                visible: Boolean(root.device?.isDefault)
                soft: true
                text: root.tr("Default")
            }
            PushButton {
                page: root
                visible: !root.device?.isDefault
                text: root.tr("Set as default")
                onClicked: root.output ? root.audio.setSink(root.shown) : root.audio.setSource(root.shown)
            }
        }

        Heading {
            page: root
            text: root.output ? root.tr("Output settings") : root.tr("Input settings")
        }
        ValueRow {
            page: root
            icon: "graphic_eq"
            title: root.tr("Format")
            value: !root.fact ? "" : [root.tr("%1 channels").arg(root.fact.channels), root.fact.bits ? root.tr("%1 bit").arg(root.fact.bits) : "", root.tr("%1 Hz").arg(root.fact.rate)].filter(Boolean).join(", ")
        }
        LevelRow {
            page: root
            icon: root.device?.muted ? "volume_off" : "volume_up"
            title: root.tr("Volume")
            level: root.device?.volume ?? 0
            onMoved: v => root.audio.setDeviceVolume(root.shown, v)
        }
        SwitchRow {
            page: root
            icon: "volume_off"
            title: root.tr("Mute")
            on: Boolean(root.device?.muted)
            onMoved: root.audio.toggleDeviceMute(root.shown)
        }
        Expander {
            page: root
            visible: Boolean(root.fact?.balances)
            open: true
            icon: "tune"
            title: root.tr("Balance")

            InnerSlider {
                page: root
                title: root.tr("Left channel")
                value: Math.round(100 * Math.min(1, 1 - (root.fact?.balance ?? 0)))
                onPicked: v => root.sound.setBalance(root.shown, 1 - v / 100)
            }
            InnerSlider {
                page: root
                title: root.tr("Right channel")
                value: Math.round(100 * Math.min(1, 1 + (root.fact?.balance ?? 0)))
                onPicked: v => root.sound.setBalance(root.shown, v / 100 - 1)
            }
        }
        EqualiserCard {
            page: root
            visible: root.output !== null
            eq: root.services?.equaliser ?? null
            sink: root.shown
        }
        AppRow {
            page: root
            bare: true
            visible: root.output !== null
            title: root.tr("Test sound")
            sub: root.tr("Plays on the left, then on the right")

            PushButton {
                page: root
                enabled: !root.sound?.testing
                text: root.sound?.testing ? root.tr("Playing...") : root.tr("Test")
                onClicked: {
                    if (enabled)
                        root.sound.test(root.shown);
                }
            }
        }
    }
    ErrorLabel {
        page: root
        text: root.sound?.error ?? ""
    }
}
