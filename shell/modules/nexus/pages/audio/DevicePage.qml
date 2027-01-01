// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// Properties of one sound device
PageBase {
    id: root

    readonly property var sound: SettingsKit.services?.sound ?? null
    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var devices: [...(root.audio?.sinks ?? []), ...(root.audio?.sources ?? [])]
    property string shown: ""
    readonly property var device: root.audio?.device(root.shown) ?? null
    readonly property bool output: root.device?.output ?? false
    readonly property var fact: root.sound?.device(root.shown) ?? null
    readonly property var off: root.sound?.off ?? []
    readonly property var microphone: SettingsKit.services?.microphone ?? null
    readonly property var cleaner: SettingsKit.services?.cleaner ?? null
    readonly property var names: SettingsKit.services?.soundNames ?? null
    readonly property string spoken: root.device && !root.output ? root.shown : ""

    readonly property var eq: SettingsKit.services?.equaliser ?? null
    readonly property string way: root.eq?.activeKey(root.shown) ?? ""

    readonly property var ways: SettingsKit.services?.headset ?? null
    readonly property var headset: root.ways?.of(root.shown) ?? null
    readonly property var player: root.ways?.player(root.shown) ?? null
    readonly property var codecs: root.ways?.codecChoices(root.player) ?? []

    title: Tr.tr("Sound devices")
    isSubPage: true
    Component.onCompleted: {
        // Chosen here from now on, whatever becomes the default one
        root.shown = root.devices.find(d => d.isDefault)?.id ?? "";
        root.sound?.hold(true);
        root.eq?.hold(true);
        root.ways?.look();
    }
    onSpokenChanged: root.microphone?.listen(root.spoken)
    Component.onDestruction: {
        root.sound?.hold(false);
        root.eq?.hold(false);
        root.microphone?.listen("");
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        PickRow {
            first: true
            last: true
            page: root
            icon: root.output ? "speaker" : "mic"
            label: root.output ? Tr.tr("Output device") : Tr.tr("Input device")
            choices: root.audio?.choices(root.devices) ?? []
            value: root.shown
            fallbackText: root.devices.length > 0 ? Tr.tr("Choose a device") : Tr.tr("No device is connected")
            onPicked: value => {
                nameRow.settle();
                root.shown = value;
            }
        }

        Group {
            visible: root.device !== null

            TextFieldRow {
                id: nameRow

                function settle(): void {
                    if (nameRow.visible && nameRow.text !== nameRow.value)
                        root.names.rename(root.shown, nameRow.text);
                }

                visible: root.names?.canRename(root.shown) ?? false
                label: Tr.tr("Name")
                subtext: root.fact?.cardName ?? ""
                maximumLength: 60
                value: root.device?.name ?? ""
                onValueChanged: write(value)
                onEditingFinished: words => root.names?.rename(root.shown, words)
            }

            RowButton {
                visible: root.names?.isRenamed(root.shown) ?? false
                icon: "undo"
                text: Tr.tr("Back to its own name")
                onClicked: root.names.takeNameBack(root.shown)
            }

            SliderRow {
                icon: root.output ? "volume_up" : "mic"
                label: Tr.tr("Volume")
                valueLabel: `${Math.round(value * 100)}%`
                to: root.audio?.loudest ?? 1
                value: root.device?.volume ?? 0
                enabled: !root.device?.muted
                onMoved: v => root.device?.setVolume(v)
            }

            ToggleRow {
                icon.name: "volume_off"
                text: Tr.tr("Muted")
                checked: root.device?.muted ?? false
                onToggled: root.device?.toggleMute()
            }

            ToggleRow {
                visible: root.spoken !== ""
                icon.name: "mic"
                text: Tr.tr("Take out echo and noise")
                subtext: Tr.tr("For recordings and calls without headphones. Browsers do it themselves")
                checked: root.cleaner?.isOn(root.spoken) ?? false
                onToggled: root.cleaner?.setOn(root.spoken, checked)
            }

            SliderRow {
                visible: Boolean(root.fact?.balances)
                icon: "tune"
                label: Tr.tr("Balance")
                valueLabel: Math.abs(value - 0.5) < 0.01 ? Tr.tr("Middle") : value < 0.5 ? Tr.tr("Left %1%").arg(Math.round(100 - value * 200)) : Tr.tr("Right %1%").arg(Math.round(value * 200 - 100))
                value: ((root.fact?.balance ?? 0) + 1) / 2
                // It stays in the middle when it is near
                onMoved: v => root.sound.setBalance(root.shown, Math.abs(v - 0.5) < 0.03 ? 0 : v * 2 - 1)
            }

            SliderRow {
                readonly property int late: root.sound?.late(root.shown) ?? 0

                visible: root.output && root.fact !== null
                icon: "schedule"
                label: Tr.tr("Sound comes too late")
                valueLabel: root.sound?.lateText(late) ?? ""
                value: late / (root.sound?.latest ?? 1)
                onMoved: v => root.sound.setLate(root.shown, v * root.sound.latest)
            }

            NoteText {
                visible: root.output && root.fact !== null
                text: root.sound?.lateHint ?? ""
            }

            ToggleRow {
                visible: false
                enabled: root.eq?.canEven(root.way) ?? false
                icon.name: "volume_up"
                text: Tr.tr("Even out quiet and loud")
                subtext: root.eq?.evenText(root.way) ?? ""
                checked: root.eq?.isEvened(root.way) ?? false
                onToggled: root.eq.setEvened(root.way, checked)
            }

            PickRow {
                visible: root.headset !== null
                page: root
                icon: "headphones"
                label: Tr.tr("Headset quality")
                subtext: root.ways?.state(root.headset) ?? ""
                choices: root.ways?.choices ?? []
                value: root.headset?.choice ?? null
                onPicked: value => root.ways.choose(root.headset.card, value)
            }

            PickRow {
                visible: root.codecs.length > 0
                page: root
                icon: "bluetooth"
                label: Tr.tr("Sound over Bluetooth")
                subtext: root.ways?.codecNow(root.player) ?? ""
                choices: root.codecs
                value: root.player?.choice ?? null
                onPicked: value => root.ways.chooseCodec(root.player.card, value)
            }

            InfoRow {
                visible: root.player !== null && root.codecs.length === 0
                label: Tr.tr("Sound over Bluetooth")
                value: root.ways?.codecNow(root.player) ?? ""
            }

            InfoRow {
                visible: root.fact !== null
                label: Tr.tr("Format")
                value: root.sound?.format(root.fact) ?? ""
            }

            RowButton {
                visible: root.output
                icon: "play_arrow"
                text: root.sound?.testing ? Tr.tr("Playing...") : Tr.tr("Test")
                subtext: Tr.tr("Plays on the left, then on the right")
                disabled: Boolean(root.sound?.testing)
                onClicked: root.sound.test(root.shown)
            }

            RowButton {
                readonly property bool current: root.device?.isDefault ?? false

                icon: "check_circle"
                text: current ? Tr.tr("This is the default device") : Tr.tr("Use as the default device")
                disabled: current
                onClicked: root.device.use()
            }

            RowButton {
                visible: Boolean(root.fact?.card)
                icon: "block"
                text: Tr.tr("Do not use this device")
                subtext: Tr.tr("All of the same sound card go together")
                onClicked: root.sound.allow(root.fact.card, root.fact.kind, false)
            }
        }

        Group {
            visible: root.spoken !== ""
            title: Tr.tr("Hear yourself")

            NoteText {
                text: Tr.tr("Speak: the bar moves.")
            }

            LevelBar {
                width: parent?.width ?? 0
                implicitHeight: 24
                level: root.microphone?.level ?? 0
            }

            RowButton {
                icon: "mic"
                text: root.microphone?.stage ? root.microphone.stageText : Tr.tr("Say something")
                subtext: root.cleaner?.isOn(root.spoken) ? Tr.tr("Four seconds are played back as they come, then without echo and noise. They are not kept") : Tr.tr("Four seconds are played back once and not kept")
                disabled: Boolean(root.microphone?.stage)
                onClicked: root.microphone.tryout()
            }
        }

        NoteText {
            bad: true
            text: root.microphone?.error || root.cleaner?.error || ""
        }

        Group {
            visible: root.off.length > 0
            title: Tr.tr("Not in use")

            Repeater {
                model: root.off

                RowButton {
                    required property var modelData

                    icon: modelData.kind === "in" ? "mic_off" : "volume_off"
                    text: modelData.name
                    subtext: Tr.tr("Click to use it again")
                    onClicked: root.sound.allow(modelData.card, modelData.kind, true)
                }
            }
        }

        NoteText {
            bad: true
            text: root.sound?.error || root.ways?.error || ""
        }
    }
}
