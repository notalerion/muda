pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var sounds: SettingsKit.services?.sounds ?? null
    readonly property var sound: SettingsKit.services?.sound ?? null

    title: Tr.tr("App volumes")
    isSubPage: true
    Component.onCompleted: root.sound?.hold(true)
    Component.onDestruction: root.sound?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.medium
            text: Tr.tr("Adjust the volume of individual apps currently playing audio.")
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        ItemList {
            visible: Audio.streams.length === 0
            first: true
            last: true
            placeholderIcon: "music_off"
            placeholderText: Tr.tr("No apps playing audio")
        }

        Repeater {
            model: ScriptModel {
                values: [...Audio.streams]
            }

            ColumnLayout {
                id: stream

                required property PwNode modelData
                required property int index
                readonly property var route: root.sound?.stream(String(stream.modelData?.id ?? "")) ?? null
                readonly property bool records: stream.route?.kind === "in"

                Layout.fillWidth: true
                Layout.topMargin: stream.index > 0 ? Tokens.spacing.medium : 0
                spacing: Tokens.spacing.extraSmall / 2

                SliderRow {
                    first: true
                    icon: Icons.getVolumeIcon(stream.modelData?.audio?.volume ?? 0, stream.modelData?.audio?.muted ?? false)
                    label: Audio.getStreamName(stream.modelData)
                    valueLabel: Strings.percentOne(value)
                    value: stream.modelData?.audio?.volume ?? 0
                    enabled: !stream.modelData?.audio?.muted
                    onMoved: v => Audio.setStreamVolume(stream.modelData, v)
                }

                ToggleRow {
                    last: !device.visible
                    text: Tr.trCtx("Muted", "audio output muted")
                    checked: stream.modelData?.audio?.muted ?? false
                    onToggled: Audio.setStreamMuted(stream.modelData, checked)
                }

                PickRow {
                    id: device

                    visible: stream.route !== null
                    last: true
                    page: root
                    icon: stream.records ? "mic" : "speaker"
                    label: stream.records ? Tr.tr("Input device") : Tr.tr("Output device")
                    choices: [{ text: Tr.tr("The default one"), value: "" }, ...(stream.records ? Audio.sources : Audio.sinks).map(n => ({ text: n.description || n.name, value: n.name }))]
                    value: stream.route?.pinned ? stream.route.device : ""
                    onPicked: value => root.sound.move(String(stream.modelData.id), value)
                }
            }
        }

        SectionHeader {
            text: Tr.tr("System")
        }

        ToggleRow {
            first: true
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
            id: events

            visible: Boolean(root.sound?.events)
            icon: "notifications"
            label: Tr.tr("System sounds")
            valueLabel: Strings.percentOne(value)
            value: root.sound?.events?.volume ?? 1
            enabled: !root.sound?.events?.muted
            onMoved: v => root.sound.setEvents(v, false)
        }

        ToggleRow {
            visible: events.visible
            last: true
            text: Tr.trCtx("Muted", "audio output muted")
            checked: root.sound?.events?.muted ?? false
            onToggled: root.sound.setEvents(root.sound.events.volume, checked)
        }

        RowButton {
            Layout.topMargin: Tokens.spacing.large - parent.spacing
            first: true
            last: true
            icon: "restart_alt"
            text: Tr.tr("Reset")
            subtext: Tr.tr("Default device and full volume for all apps")
            onClicked: root.sound?.reset()
        }

        NoteText {
            bad: true
            text: root.sound?.error ?? ""
        }
    }
}
