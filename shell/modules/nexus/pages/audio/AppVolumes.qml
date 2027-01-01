pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var streams: root.audio?.streams ?? []
    readonly property var sounds: SettingsKit.services?.sounds ?? null
    readonly property var sound: SettingsKit.services?.sound ?? null

    title: Tr.tr("App volumes")
    isSubPage: true
    readonly property var unheard: SettingsKit.services?.unheard ?? null

    Component.onCompleted: {
        root.sound?.hold(true);
        root.unheard?.hold(true);
    }
    Component.onDestruction: {
        root.sound?.hold(false);
        root.unheard?.hold(false);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            visible: Boolean(root.unheard?.text)
            first: true

            InfoRow {
                icon: "volume_off"
                label: root.unheard?.text ?? ""
                actions: root.unheard?.press ? [{ text: root.unheard.press, run: () => root.unheard.mend() }] : []
            }
        }

        Group {
            visible: root.streams.length === 0
            first: true

            InfoRow {
                icon: "music_off"
                label: Tr.tr("No apps playing audio")
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.streams
            }

            Group {
                id: stream

                required property var modelData
                required property int index
                readonly property var route: root.sound?.stream(stream.modelData?.id ?? "") ?? null
                readonly property bool records: stream.modelData?.plays === false

                first: stream.index === 0

                SliderRow {
                    icon: Icons.getVolumeIcon(stream.modelData?.volume ?? 0, stream.modelData?.muted ?? false)
                    label: stream.modelData?.name ?? ""
                    valueLabel: Strings.percentOne(value)
                    to: root.audio?.loudest ?? 1
                    value: stream.modelData?.volume ?? 0
                    enabled: !stream.modelData?.muted
                    onMoved: v => stream.modelData.setVolume(v)
                }

                ToggleRow {
                    text: Tr.trCtx("Muted", "audio output muted")
                    checked: stream.modelData?.muted ?? false
                    onToggled: stream.modelData.toggleMute()
                }

                Repeater {
                    model: stream.route !== null ? 1 : 0

                    PickRow {
                        page: root
                        icon: stream.records ? "mic" : "speaker"
                        label: stream.records ? Tr.tr("Input device") : Tr.tr("Output device")
                        choices: [{ text: Tr.tr("The default one"), value: "" }, ...root.audio.choices(root.audio.devicesFor(stream.modelData))]
                        value: stream.route?.pinned ? stream.route.device : ""
                        onPicked: value => root.sound.move(stream.modelData.id, value)
                    }
                }
            }
        }

        Group {
            title: Tr.tr("System sounds")

            ToggleRow {
                icon.name: "volume_up"
                text: Tr.tr("Play system sounds")
                subtext: Tr.tr("Silent in do not disturb, in full screen and while a program uses the microphone")
                checked: root.sounds?.on ?? false
                onToggled: root.sounds.setOn(checked)
            }

            Repeater {
                model: root.sounds?.on ? root.sounds.events.length : 0

                ToggleRow {
                    required property int index
                    readonly property var event: root.sounds.events[index]

                    text: event.text
                    checked: event.on
                    onToggled: root.sounds.setEvent(event.id, checked)
                }
            }

            SliderRow {
                visible: Boolean(root.sound?.events)
                icon: "notifications"
                label: Tr.tr("Volume")
                valueLabel: Strings.percentOne(value)
                value: root.sound?.events?.volume ?? 1
                enabled: !root.sound?.events?.muted
                onMoved: v => root.sound.setEvents(v, false)
            }

            ToggleRow {
                visible: Boolean(root.sound?.events)
                text: Tr.trCtx("Muted", "audio output muted")
                checked: root.sound?.events?.muted ?? false
                onToggled: root.sound.setEvents(root.sound.events.volume, checked)
            }
        }

        Group {
            RowButton {
                icon: "restart_alt"
                text: Tr.tr("Reset")
                subtext: Tr.tr("Default device and full volume for all apps")
                onClicked: root.sound?.reset()
            }
        }

        NoteText {
            bad: true
            text: root.sound?.error ?? ""
        }
    }
}
