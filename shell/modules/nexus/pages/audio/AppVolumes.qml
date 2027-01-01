pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var streams: root.audio?.streams ?? []
    readonly property var sounds: SettingsKit.services?.sounds ?? null
    readonly property var sound: SettingsKit.services?.sound ?? null

    title: Tr.tr("App volumes")
    readonly property var unheard: SettingsKit.services?.unheard ?? null

    reads: [root.sound, root.unheard]

    SettingRows {
        visible: Boolean(root.unheard?.text)
        first: true
        table: [
            {
                icon: "volume_off", text: () => root.unheard?.text,
                actions: () => root.unheard?.press ? [{ text: root.unheard.press, run: () => root.unheard.mend() }] : []
            }
        ]
    }

    SettingRows {
        visible: root.streams.length === 0
        first: true
        table: [{ icon: "music_off", text: Tr.tr("No apps playing audio"), value: "" }]
    }

    Repeater {
        model: ScriptModel {
            values: root.streams
        }

        SettingRows {
            id: stream
            required property var modelData
            required property int index
            readonly property var route: root.sound?.stream(stream.modelData?.id ?? "") ?? null
            readonly property bool records: stream.modelData?.plays === false
            first: stream.index === 0
            page: root
            table: [
                {
                    icon: () => Icons.getVolumeIcon(stream.modelData?.volume ?? 0, stream.modelData?.muted ?? false), text: () => stream.modelData?.name,
                    off: () => stream.modelData?.muted, low: 0, high: 1, beyond: () => root.audio?.loudest ?? 1,
                    get: () => stream.modelData?.volume ?? 0, set: v => stream.modelData.setVolume(v)
                },
                { text: Tr.trCtx("Muted", "audio output muted"), get: () => stream.modelData?.muted, set: on => stream.modelData.toggleMute() },
                {
                    icon: () => stream.records ? "mic" : "speaker", text: () => stream.records ? Tr.tr("Input device") : Tr.tr("Output device"),
                    shown: () => stream.route !== null, long: true,
                    choices: () => [{ text: Tr.tr("The default one"), value: "" }, ...root.audio.choices(root.audio.devicesFor(stream.modelData))],
                    get: () => stream.route?.pinned ? stream.route.device : "", set: value => root.sound.move(stream.modelData.id, value)
                }
            ]
        }
    }

    SettingRows {
        title: Tr.tr("System sounds")
        table: [
            {
                icon: "volume_up", text: Tr.tr("Play system sounds"), about: Tr.tr("Silent in do not disturb, in full screen and while a program uses the microphone"),
                get: () => root.sounds?.on, set: on => root.sounds.setOn(on)
            },
            { each: () => root.sounds?.on ? root.sounds.events : [], row: one => ({ text: one.text, get: () => one.on, set: on => root.sounds.setEvent(one.id, on) }) },
            {
                icon: "notifications", text: Tr.tr("Volume"),
                shown: () => root.sound?.events, off: () => root.sound?.events?.muted, low: 0, high: 1,
                get: () => root.sound?.events?.volume ?? 1, set: v => root.sound.setEvents(v, false)
            },
            {
                text: Tr.trCtx("Muted", "audio output muted"),
                shown: () => root.sound?.events,
                get: () => root.sound?.events?.muted, set: on => root.sound.setEvents(root.sound.events.volume, on)
            }
        ]
    }

    SettingRows {
        table: [{ icon: "restart_alt", text: Tr.tr("Reset"), about: Tr.tr("Default device and full volume for all apps"), run: () => root.sound?.reset() }]
    }

    NoteText {
        bad: true
        text: root.sound?.error ?? ""
    }
}
