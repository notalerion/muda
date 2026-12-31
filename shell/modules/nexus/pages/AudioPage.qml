pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var eq: SettingsKit.services?.equaliser ?? null

    title: Tr.tr("Audio")
    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    component Devices: Repeater {
        id: devices

        required property var nodes
        required property PwNode current
        required property string sign

        signal chosen(node: PwNode)

        function byName(nodes: var): var {
            const name = n => n.description || n.name || "";
            return [...nodes].sort((a, b) => name(a).localeCompare(name(b)));
        }

        model: ScriptModel {
            values: devices.byName(devices.nodes)
        }

        OptionRow {
            required property PwNode modelData

            icon: devices.sign
            label: modelData?.description || modelData?.name || Tr.trCtx("Unknown", "unknown audio device")
            active: modelData === devices.current
            onPicked: devices.chosen(modelData)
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
                icon: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                label: Tr.tr("Volume")
                valueLabel: Strings.percentOne(value)
                value: Audio.volume
                enabled: !Audio.muted
                onMoved: v => Audio.setVolume(v)
            }

            ToggleRow {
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
                nodes: Audio.sinks
                current: Audio.sink
                sign: "speaker"
                onChosen: node => Audio.setAudioSink(node)
            }
        }

        Group {
            title: Tr.trCtx("Input", "audio input")

            SliderRow {
                icon: Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted)
                label: Tr.tr("Volume")
                valueLabel: Strings.percentOne(value)
                value: Audio.sourceVolume
                enabled: !Audio.sourceMuted
                onMoved: v => Audio.setSourceVolume(v)
            }

            ToggleRow {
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
                nodes: Audio.sources
                current: Audio.source
                sign: "mic"
                onChosen: node => Audio.setAudioSource(node)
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

            StepperRow {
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
