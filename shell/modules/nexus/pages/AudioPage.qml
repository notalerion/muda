pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var audio: SettingsKit.services?.audio ?? null
    readonly property var eq: SettingsKit.services?.equaliser ?? null

    readonly property var together: SettingsKit.services?.together ?? null

    title: Tr.tr("Audio")
    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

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

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.trCtx("Output", "audio output")

            SliderRow {
                visible: Audio.sinks.length > 0
                icon: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                label: Tr.tr("Volume")
                valueLabel: Strings.percentOne(value)
                to: Audio.loudest
                value: Audio.volume
                enabled: !Audio.muted
                onMoved: v => Audio.setVolume(v)
            }

            ToggleRow {
                visible: Audio.sinks.length > 0
                text: Tr.trCtx("Muted", "audio output muted")
                checked: Audio.muted
                onToggled: Audio.setStreamMuted(Audio.sink, checked)
            }

            InfoRow {
                visible: Audio.sinks.length === 0
                icon: "speaker"
                label: Tr.trCtx("No output devices", "no audio outputs")
            }

            Devices {
                list: root.audio?.sinks ?? []
                sign: "speaker"
            }
        }

        Group {
            visible: alsoOn.count > 0
            title: Tr.tr("Play together")

            Repeater {
                id: alsoOn

                model: ScriptModel {
                    values: root.together?.others ?? []
                }

                ToggleRow {
                    required property var modelData

                    text: root.together?.title(modelData?.name ?? "") ?? ""
                    subtext: Tr.tr("In step with the first one, at its own volume")
                    checked: root.together?.isOn(modelData?.id ?? "") ?? false
                    onToggled: root.together.setOn(modelData.id, checked)
                }
            }

            Repeater {
                model: ScriptModel {
                    values: root.together?.alongside ?? []
                }

                SliderRow {
                    required property var modelData

                    icon: "speaker"
                    label: modelData?.name ?? ""
                    valueLabel: Strings.percentOne(value)
                    value: modelData?.volume ?? 0
                    to: Audio.loudest
                    enabled: !modelData?.muted
                    onMoved: v => modelData.setVolume(v)
                }
            }

            NoteText {
                bad: true
                visible: text !== ""
                text: root.together?.error ?? ""
            }
        }

        Group {
            title: Tr.trCtx("Input", "audio input")

            SliderRow {
                visible: Audio.sources.length > 0
                icon: Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted)
                label: Tr.tr("Volume")
                valueLabel: Strings.percentOne(value)
                to: Audio.loudest
                value: Audio.sourceVolume
                enabled: !Audio.sourceMuted
                onMoved: v => Audio.setSourceVolume(v)
            }

            ToggleRow {
                visible: Audio.sources.length > 0
                text: Tr.trCtx("Muted", "audio input muted")
                checked: Audio.sourceMuted
                onToggled: Audio.setStreamMuted(Audio.source, checked)
            }

            InfoRow {
                visible: Audio.sources.length === 0
                icon: "mic_off"
                label: Tr.trCtx("No input devices", "no audio inputs")
            }

            Devices {
                list: root.audio?.sources ?? []
                sign: "mic"
            }
        }

        Group {
            title: Tr.tr("More")

            NavRow {
                icon: "tune"
                text: Tr.tr("App volumes")
                subtext: Audio.streams.length === 0 ? Tr.tr("No apps playing audio") : Tr.trN("%n app playing audio", "%n apps playing audio", Audio.streams.length)
                onClicked: root.nState.openSubPage("audio/AppVolumes.qml")
            }

            NavRow {
                icon: "graphic_eq"
                text: Tr.tr("Equaliser")
                subtext: !root.eq?.available ? (root.eq?.problem ?? "") : root.eq.on ? Tr.tr("On: %1").arg(root.eq.presetName) : Tr.tr("Off")
                onClicked: root.nState.openSubPage("audio/EqualiserPage.qml")
            }

            NavRow {
                icon: "speaker"
                text: Tr.tr("Sound devices")
                subtext: Tr.tr("Balance, format, test, which ones to use")
                onClicked: root.nState.openSubPage("audio/DevicePage.qml")
            }

            ToggleRow {
                icon.name: "volume_up"
                text: Tr.tr("Only one plays at a time")
                subtext: Tr.tr("What you start, or a call, pauses what played before. Afterwards that goes on")
                checked: Players.oneAtATime.on
                onToggled: Players.oneAtATime.setOn(checked)
            }

            StepperRow {
                icon: "volume_up"
                label: Tr.tr("Max volume")
                subtext: Tr.tr("Above 100 % the sound may be distorted")
                value: Math.round(GlobalConfig.services.maxVolume * 100)
                from: 50
                to: 200
                stepSize: 5
                onMoved: v => GlobalConfig.services.maxVolume = v / 100
            }
        }
    }
}
