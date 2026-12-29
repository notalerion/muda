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

// Properties of one sound device
PageBase {
    id: root

    readonly property var sound: SettingsKit.services?.sound ?? null
    readonly property var nodes: [...Audio.sinks, ...Audio.sources]
    property string shown: Audio.sink?.name ?? ""
    readonly property var node: root.nodes.find(n => n.name === root.shown) ?? null
    readonly property bool output: Audio.sinks.some(n => n.name === root.shown)
    readonly property var fact: root.sound?.device(root.shown) ?? null
    readonly property var off: root.sound?.off ?? []

    title: Tr.tr("Sound devices")
    isSubPage: true
    Component.onCompleted: {
        // Chosen here from now on, whatever becomes the default one
        root.shown = Audio.sink?.name ?? Audio.source?.name ?? "";
        root.sound?.hold(true);
    }
    Component.onDestruction: root.sound?.hold(false)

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
            choices: root.nodes.map(n => ({ text: n.description || n.name, value: n.name }))
            value: root.shown
            fallbackText: root.nodes.length > 0 ? Tr.tr("Choose a device") : Tr.tr("No device is connected")
            onPicked: value => root.shown = value
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large - parent.spacing
            visible: root.node !== null
            spacing: parent.spacing

            SliderRow {
                first: true
                icon: root.output ? "volume_up" : "mic"
                label: Tr.tr("Volume")
                valueLabel: `${Math.round(value * 100)}%`
                value: root.node?.audio?.volume ?? 0
                enabled: !root.node?.audio?.muted
                onMoved: v => {
                    if (root.node?.audio)
                        root.node.audio.volume = v;
                }
            }

            ToggleRow {
                text: Tr.tr("Muted")
                checked: root.node?.audio?.muted ?? false
                onToggled: {
                    if (root.node?.audio)
                        root.node.audio.muted = checked;
                }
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

            InfoRow {
                visible: root.fact !== null
                label: Tr.tr("Format")
                value: !root.fact ? "" : [Tr.tr("%1 channels").arg(root.fact.channels), root.fact.bits ? Tr.tr("%1 bit").arg(root.fact.bits) : "", Tr.tr("%1 Hz").arg(root.fact.rate)].filter(Boolean).join(", ")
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
                last: !deny.visible
                readonly property bool current: root.node === (root.output ? Audio.sink : Audio.source)

                icon: "check_circle"
                text: current ? Tr.tr("This is the default device") : Tr.tr("Use as the default device")
                disabled: current
                onClicked: root.output ? Audio.setAudioSink(root.node) : Audio.setAudioSource(root.node)
            }

            RowButton {
                id: deny

                visible: Boolean(root.fact?.card)
                last: true
                icon: "block"
                text: Tr.tr("Do not use this device")
                subtext: Tr.tr("All of the same sound card go together")
                onClicked: root.sound.allow(root.fact.card, root.fact.kind, false)
            }
        }

        SectionHeader {
            visible: root.off.length > 0
            text: Tr.tr("Not in use")
        }

        Repeater {
            model: root.off

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.off.length - 1
                icon: modelData.kind === "in" ? "mic_off" : "volume_off"
                text: modelData.name
                subtext: Tr.tr("Click to use it again")
                onClicked: root.sound.allow(modelData.card, modelData.kind, true)
            }
        }

        NoteText {
            bad: true
            text: root.sound?.error ?? ""
        }
    }
}
