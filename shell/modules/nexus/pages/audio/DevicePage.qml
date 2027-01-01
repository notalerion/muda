// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// Properties of one sound device
RowsPage {
    id: root

    readonly property var sound: SettingsKit.services?.sound ?? null
    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var devices: [...(root.audio?.sinks ?? []), ...(root.audio?.sources ?? [])]
    property string shown: ""
    readonly property var device: root.audio?.device(root.shown) ?? null
    readonly property bool output: root.device?.output ?? false
    readonly property var fact: root.sound?.device(root.shown) ?? null
    readonly property var off: root.sound?.off ?? []
    readonly property int late: root.sound?.late(root.shown) ?? 0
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
    reads: [root.sound, root.eq]
    Component.onCompleted: {
        // Chosen here from now on, whatever becomes the default one
        root.shown = root.devices.find(d => d.isDefault)?.id ?? "";
        root.ways?.look();
    }
    onSpokenChanged: root.microphone?.listen(root.spoken)
    Component.onDestruction: root.microphone?.listen("")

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

        RowTable {
            page: root
            table: [
                { icon: "undo", text: Tr.tr("Back to its own name"), shown: () => root.names?.isRenamed(root.shown) ?? false, run: () => root.names.takeNameBack(root.shown) },
                {
                    icon: () => root.output ? "volume_up" : "mic", text: Tr.tr("Volume"),
                    off: () => root.device?.muted, low: 0, high: 1, beyond: () => root.audio?.loudest ?? 1,
                    get: () => root.device?.volume ?? 0, set: v => root.device?.setVolume(v)
                },
                { icon: "volume_off", text: Tr.tr("Muted"), get: () => root.device?.muted ?? false, set: () => root.device?.toggleMute() },
                {
                    icon: "mic", text: Tr.tr("Take out echo and noise"), about: Tr.tr("For recordings and calls without headphones. Browsers do it themselves"),
                    shown: () => root.spoken !== "", get: () => root.cleaner?.isOn(root.spoken) ?? false, set: on => root.cleaner?.setOn(root.spoken, on)
                },
                {
                    icon: "tune", text: Tr.tr("Balance"),
                    shown: () => root.fact?.balances, low: 0, high: 1,
                    words: value => Math.abs(value - 0.5) < 0.01 ? Tr.tr("Middle") : value < 0.5 ? Tr.tr("Left %1%").arg(Math.round(100 - value * 200)) : Tr.tr("Right %1%").arg(Math.round(value * 200 - 100)),
                    get: () => ((root.fact?.balance ?? 0) + 1) / 2, set: v => root.sound.setBalance(root.shown, Math.abs(v - 0.5) < 0.03 ? 0 : v * 2 - 1)
                },
                {
                    icon: "schedule", text: Tr.tr("Sound comes too late"),
                    shown: () => root.output && root.fact !== null, low: 0, high: 1, words: value => root.sound?.lateText(root.late) ?? "",
                    get: () => root.late / (root.sound?.latest ?? 1), set: v => root.sound.setLate(root.shown, v * root.sound.latest)
                },
                { note: () => root.sound?.lateHint, shown: () => root.output && root.fact !== null },
                {
                    icon: "volume_up", text: Tr.tr("Even out quiet and loud"), about: () => root.eq?.evenText(root.way),
                    shown: () => false, off: () => !(root.eq?.canEven(root.way) ?? false),
                    get: () => root.eq?.isEvened(root.way), set: on => root.eq.setEvened(root.way, on)
                },
                {
                    icon: "headphones", text: Tr.tr("Headset quality"), about: () => root.ways?.state(root.headset),
                    shown: () => root.headset !== null, long: true, choices: () => root.ways?.choices,
                    get: () => root.headset?.choice, set: value => root.ways.choose(root.headset.card, value)
                },
                {
                    icon: "bluetooth", text: Tr.tr("Sound over Bluetooth"), about: () => root.ways?.codecNow(root.player),
                    shown: () => root.codecs.length > 0, long: true, choices: () => root.codecs,
                    get: () => root.player?.choice, set: value => root.ways.chooseCodec(root.player.card, value)
                },
                { text: Tr.tr("Sound over Bluetooth"), shown: () => root.player !== null && root.codecs.length === 0, value: () => root.ways?.codecNow(root.player) ?? "" },
                { text: Tr.tr("Format"), shown: () => root.fact !== null, value: () => root.sound?.format(root.fact) ?? "" },
                {
                    icon: "play_arrow", text: () => root.sound?.testing ? Tr.tr("Playing...") : Tr.tr("Test"), about: Tr.tr("Plays on the left, then on the right"),
                    shown: () => root.output, off: () => Boolean(root.sound?.testing), run: () => root.sound.test(root.shown)
                },
                {
                    icon: "check_circle", text: () => root.device?.isDefault ? Tr.tr("This is the default device") : Tr.tr("Use as the default device"),
                    off: () => root.device?.isDefault ?? false,
                    run: () => root.device.use()
                },
                {
                    icon: "block", text: Tr.tr("Do not use this device"), about: Tr.tr("All of the same sound card go together"),
                    shown: () => root.fact?.card,
                    run: () => root.sound.allow(root.fact.card, root.fact.kind, false)
                }
            ]
        }
    }

    Group {
        visible: root.spoken !== ""
        title: Tr.tr("Hear yourself")

        RowTable {
            table: [{ note: Tr.tr("Speak: the bar moves.") }]
        }

        LevelBar {
            width: parent?.width ?? 0
            implicitHeight: 24
            level: root.microphone?.level ?? 0
        }

        RowTable {
            table: [
                {
                    icon: "mic", text: () => root.microphone?.stage ? root.microphone.stageText : Tr.tr("Say something"),
                    about: () => root.cleaner?.isOn(root.spoken) ? Tr.tr("Four seconds are played back as they come, then without echo and noise. They are not kept") : Tr.tr("Four seconds are played back once and not kept"),
                    off: () => root.microphone?.stage,
                    run: () => root.microphone.tryout()
                }
            ]
        }
    }

    NoteText {
        bad: true
        text: root.microphone?.error || root.cleaner?.error || ""
    }

    SettingRows {
        visible: root.off.length > 0
        title: Tr.tr("Not in use")
        table: [
            {
                each: () => root.off,
                row: one => ({
                    icon: one.kind === "in" ? "mic_off" : "volume_off", text: one.name, about: Tr.tr("Click to use it again"),
                    run: () => root.sound.allow(one.card, one.kind, true)
                })
            }
        ]
    }

    NoteText {
        bad: true
        text: root.sound?.error || root.ways?.error || ""
    }
}
