pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var eq: SettingsKit.services?.equaliser ?? null

    readonly property var together: SettingsKit.services?.together ?? null

    title: Tr.tr("Audio")
    reads: root.eq

    component Devices: Repeater {
        id: devices

        required property var list
        required property string sign

        model: ScriptModel {
            values: [...devices.list].sort((a, b) => a.name.localeCompare(b.name))
        }

        OptionRow {
            required property var modelData

            icon: devices.sign
            picture: modelData ? SettingsKit.devicePicture(`${SettingsKit.services?.soundNames.pictureWord(modelData.id) ?? ""} ${modelData.id} ${modelData.name}`, devices.sign === "mic" ? "microphone" : "speaker") : ""
            label: modelData?.name ?? ""
            active: modelData?.isDefault ?? false
            onPicked: modelData.use()
        }
    }

    Group {
        first: true
        title: Tr.trCtx("Output", "audio output")

        RowTable {
            table: [
                {
                    icon: () => Icons.getVolumeIcon(Audio.volume, Audio.muted), text: Tr.tr("Volume"),
                    shown: () => Audio.sinks.length > 0, off: () => Audio.muted, low: 0, high: 1, beyond: () => Audio.loudest,
                    get: () => Audio.volume, set: v => Audio.setVolume(v)
                },
                { text: Tr.trCtx("Muted", "audio output muted"), shown: () => Audio.sinks.length > 0, get: () => Audio.muted, set: on => Audio.setStreamMuted(Audio.sink, on) },
                { icon: "speaker", text: Tr.trCtx("No output devices", "no audio outputs"), shown: () => Audio.sinks.length === 0, value: "" }
            ]
        }

        Devices {
            list: root.audio?.sinks ?? []
            sign: "speaker"
        }
    }

    SettingRows {
        visible: (root.together?.others.length ?? 0) > 0
        title: Tr.tr("Play together")
        table: [
            {
                each: () => root.together?.others,
                row: one => ({
                    text: root.together?.title(one?.name ?? ""), about: Tr.tr("In step with the first one, at its own volume"),
                    get: () => root.together?.isOn(one?.id ?? ""), set: on => root.together.setOn(one.id, on)
                })
            },
            {
                each: () => root.together?.alongside,
                row: one => ({
                    icon: "speaker", text: one?.name,
                    off: () => one?.muted, low: 0, high: 1, beyond: Audio.loudest,
                    get: () => one?.volume ?? 0, set: v => one.setVolume(v)
                })
            },
            { note: () => root.together?.error, bad: true }
        ]
    }

    Group {
        title: Tr.trCtx("Input", "audio input")

        RowTable {
            table: [
                {
                    icon: () => Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted), text: Tr.tr("Volume"),
                    shown: () => Audio.sources.length > 0, off: () => Audio.sourceMuted, low: 0, high: 1, beyond: () => Audio.loudest,
                    get: () => Audio.sourceVolume, set: v => Audio.setSourceVolume(v)
                },
                { text: Tr.trCtx("Muted", "audio input muted"), shown: () => Audio.sources.length > 0, get: () => Audio.sourceMuted, set: on => Audio.setStreamMuted(Audio.source, on) },
                { icon: "mic_off", text: Tr.trCtx("No input devices", "no audio inputs"), shown: () => Audio.sources.length === 0, value: "" }
            ]
        }

        Devices {
            list: root.audio?.sources ?? []
            sign: "mic"
        }
    }

    SettingRows {
        title: Tr.tr("More")
        nState: root.nState
        table: [
            {
                icon: "tune", text: Tr.tr("App volumes"),
                about: () => Audio.streams.length === 0 ? Tr.tr("No apps playing audio") : Tr.trN("%n app playing audio", "%n apps playing audio", Audio.streams.length),
                page: "audio/AppVolumes.qml"
            },
            {
                icon: "graphic_eq", text: Tr.tr("Equaliser"),
                about: () => !root.eq?.available ? (root.eq?.problem ?? "") : root.eq.on ? Tr.tr("On: %1").arg(root.eq.presetName) : Tr.tr("Off"),
                page: "audio/EqualiserPage.qml"
            },
            { icon: "speaker", text: Tr.tr("Sound devices"), about: Tr.tr("Balance, format, test, which ones to use"), page: "audio/DevicePage.qml" },
            {
                icon: "volume_up", text: Tr.tr("Only one plays at a time"),
                about: Tr.tr("What you start, or a call, pauses what played before. Afterwards that goes on"),
                get: () => Players.oneAtATime.on, set: on => Players.oneAtATime.setOn(on)
            },
            {
                icon: "volume_up", text: Tr.tr("Max volume"), about: Tr.tr("Above 100 % the sound may be distorted"),
                get: () => Math.round(GlobalConfig.services.maxVolume * 100), set: v => GlobalConfig.services.maxVolume = v / 100, from: 50, to: 200, step: 5
            }
        ]
    }
}
