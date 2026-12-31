// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var audio: root.services?.audio ?? null
    readonly property var outputs: root.audio?.sinks ?? []
    readonly property var inputs: root.audio?.sources ?? []
    readonly property var streams: root.audio?.streams ?? []

    readonly property var sound: root.services?.sound ?? null
    readonly property var sounds: root.services?.sounds ?? null
    property var held: null

    onSoundChanged: {
        if (root.sound && !root.held) {
            root.held = root.sound;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Heading {
        page: root
        topPadding: 0
        text: root.tr("System")
    }
    ComboRow {
        page: root
        icon: "speaker"
        title: root.tr("Output device")
        choices: root.outputs.map(d => ({ text: d.name, value: d.id }))
        value: root.outputs.find(d => d.isDefault)?.id ?? null
        otherText: root.tr("No output device found")
        onPicked: v => root.audio.setSink(v)
    }
    ComboRow {
        page: root
        icon: "mic"
        title: root.tr("Input device")
        choices: root.inputs.map(d => ({ text: d.name, value: d.id }))
        value: root.inputs.find(d => d.isDefault)?.id ?? null
        otherText: root.tr("No input device found")
        onPicked: v => root.audio.setSource(v)
    }
    LevelRow {
        page: root
        icon: root.audio?.muted ? "volume_off" : "volume_up"
        title: root.tr("Volume")
        enabled: root.outputs.length > 0
        level: root.audio?.volume ?? 0
        onMoved: v => root.audio.setVolume(v)
    }

    Heading {
        page: root
        text: root.tr("System sounds")
    }
    SwitchRow {
        page: root
        icon: "notifications"
        title: root.tr("Play system sounds")
        sub: root.tr("Silent in do not disturb, in full screen and while a program uses the microphone")
        on: Boolean(root.sounds?.on)
        onMoved: v => root.sounds.setOn(v)
    }
    Repeater {
        model: root.sounds?.on ? root.sounds.events.length : 0

        SwitchRow {
            required property int index
            readonly property var event: root.sounds.events[index]

            page: root
            title: event.text
            on: event.on
            onMoved: v => root.sounds.setEvent(event.id, v)
        }
    }

    Heading {
        page: root
        text: root.tr("Apps")
    }
    LevelRow {
        page: root
        visible: Boolean(root.sound?.events)
        icon: root.sound?.events?.muted ? "volume_off" : "notifications"
        title: root.tr("System sounds")
        level: root.sound?.events?.volume ?? 1
        onMoved: v => root.sound.setEvents(v, false)
    }
    Repeater {
        // By number: the row stays while its volume is dragged
        model: root.streams.length

        Expander {
            id: row

            required property int index
            readonly property var stream: root.streams[row.index] ?? null
            readonly property var route: root.sound?.stream(row.stream?.id ?? "") ?? null
            readonly property bool records: row.route?.kind === "in"

            page: root
            picture: root.services?.apps?.iconForAny([row.stream?.name ?? ""]) ?? ""
            icon: "apps"
            title: row.stream?.name ?? ""
            sub: row.records ? root.tr("Uses the microphone") : ""
            value: row.stream?.muted ? root.tr("Muted") : Math.round((row.stream?.volume ?? 0) * 100) + "%"

            InnerSlider {
                page: root
                title: root.tr("Volume")
                to: Math.round((root.sys?.maxVolume ?? 1) * 100)
                value: Math.round((row.stream?.volume ?? 0) * 100)
                onPicked: v => root.audio.setStreamVolume(row.stream.id, v / 100)
            }
            InnerRow {
                page: root
                title: root.tr("Mute")

                RowSwitch {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    on: Boolean(row.stream?.muted)
                    onMoved: root.audio.toggleStreamMute(row.stream.id)
                }
            }
            InnerCombo {
                page: root
                visible: row.route !== null
                title: row.records ? root.tr("Input device") : root.tr("Output device")
                choices: [{ text: root.tr("Default"), value: "" }, ...(row.records ? root.inputs : root.outputs).map(d => ({ text: d.name, value: d.id }))]
                value: row.route?.pinned ? row.route.device : ""
                onPicked: v => root.sound.move(row.stream.id, v)
            }
        }
    }
    Label {
        page: root
        visible: root.streams.length === 0
        soft: true
        text: root.tr("No app is playing")
    }
    AppRow {
        page: root
        bare: true
        title: root.tr("Reset")
        sub: root.tr("Default device and full volume for all apps")

        PushButton {
            page: root
            text: root.tr("Reset")
            onClicked: root.sound.reset()
        }
    }
    ErrorLabel {
        page: root
        text: root.sound?.error ?? ""
    }
}
