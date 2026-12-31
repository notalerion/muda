// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Devices, their volume, balance and test, and the volume of every app
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var audio: root.services?.audio ?? null
    readonly property var sound: root.services?.sound ?? null
    readonly property var sounds: root.services?.sounds ?? null
    readonly property var sinks: root.audio?.sinks ?? []
    readonly property var sources: root.audio?.sources ?? []
    readonly property var streams: root.audio?.streams ?? []
    property var held: null

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    onSoundChanged: {
        if (root.sound && !root.held) {
            root.held = root.sound;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Side {
        title: root.tr("Output")
        kind: "out"
        devices: root.sinks
        level: root.audio?.volume ?? 0
        muted: Boolean(root.audio?.muted)
        onPicked: id => root.audio.setSink(id)
        onMoved: v => root.audio.setVolume(v)
        onMuteMoved: root.audio.toggleMute()
    }
    EqualiserGroup {
        kit: root.kit
        eq: root.services?.equaliser ?? null
    }
    Side {
        title: root.tr("Input")
        kind: "in"
        devices: root.sources
        level: root.audio?.micVolume ?? 0
        muted: Boolean(root.audio?.micMuted)
        onPicked: id => root.audio.setSource(id)
        onMoved: v => root.audio.setMicVolume(v)
        onMuteMoved: root.audio.toggleMicMute()
    }

    Group {
        kit: root.kit
        title: root.tr("Apps")

        Level {
            kit: root.kit
            visible: Boolean(root.sound?.events)
            icon: root.sound?.events?.muted ? "volume_off" : "volume_up"
            title: root.tr("System sounds")
            level: root.sound?.events?.volume ?? 1
            onMoved: v => root.sound.setEvents(v, false)
        }
        Repeater {
            // By number: the row stays while its volume is dragged
            model: root.streams.length

            Flow {
                id: app

                required property int index
                readonly property var stream: root.streams[app.index] ?? null
                readonly property var route: root.sound?.stream(app.stream?.id ?? "") ?? null

                width: parent?.width ?? 0
                z: route.expanded ? 10 : 0

                Level {
                    kit: root.kit
                    icon: app.stream?.muted ? "volume_off" : "volume_up"
                    title: app.stream?.name ?? ""
                    level: app.stream?.volume ?? 0
                    onMoved: v => root.audio.setStreamVolume(app.stream.id, v)
                }
                Toggle {
                    kit: root.kit
                    title: root.tr("Mute")
                    on: Boolean(app.stream?.muted)
                    onMoved: root.audio.toggleStreamMute(app.stream.id)
                }
                Choice {
                    id: route

                    kit: root.kit
                    visible: app.route !== null
                    title: app.route?.kind === "in" ? root.tr("Input") : root.tr("Output")
                    choices: [{ text: root.tr("Default"), value: "" }, ...(app.route?.kind === "in" ? root.sources : root.sinks).map(d => ({ text: d.name, value: d.id }))]
                    value: app.route?.pinned ? app.route.device : ""
                    onPicked: v => root.sound.move(app.stream.id, v)
                }
            }
        }
        Line {
            kit: root.kit
            title: root.streams.length ? root.tr("All apps") : root.tr("No app is playing")
            actions: [{ text: root.tr("Reset"), run: () => root.sound.reset() }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("System sounds")

        Toggle {
            kit: root.kit
            title: root.tr("Play system sounds")
            sub: root.tr("Silent in do not disturb, in full screen and while a program uses the microphone")
            on: Boolean(root.sounds?.on)
            onMoved: v => root.sounds.setOn(v)
        }
        Repeater {
            model: root.sounds?.on ? root.sounds.events.length : 0

            Toggle {
                required property int index
                readonly property var event: root.sounds.events[index]

                kit: root.kit
                title: event.text
                on: event.on
                onMoved: v => root.sounds.setEvent(event.id, v)
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Limit")

        Toggle {
            kit: root.kit
            title: root.tr("Volume above 100%")
            sub: root.tr("Louder than intended; the sound may be distorted")
            on: (root.sys?.maxVolume ?? 1) > 1
            onMoved: v => root.sys.setMaxVolume(v ? 1.5 : 1)
        }
    }

    Line {
        kit: root.kit
        visible: (root.sound?.error ?? "") !== ""
        bad: true
        title: root.tr("That did not work")
        sub: root.sound?.error ?? ""
    }

    // Everything of one direction: devices, volume, and the default one in detail
    component Side: Group {
        id: side

        property string kind
        property var devices: []
        property real level: 0
        property bool muted: false
        readonly property var chosen: side.devices.find(d => d.isDefault) ?? null
        readonly property var fact: root.sound?.device(side.chosen?.id ?? "") ?? null

        signal picked(id: string)
        signal moved(level: real)
        signal muteMoved

        kit: root.kit

        Repeater {
            model: side.devices

            Line {
                id: device

                required property var modelData
                readonly property var fact: root.sound?.device(device.modelData.id) ?? null

                kit: root.kit
                icon: side.kind === "out" ? "volume_up" : "mic"
                title: device.modelData.name
                sub: !device.fact ? "" : [root.tr("%1 channels").arg(device.fact.channels), device.fact.bits ? root.tr("%1 bit").arg(device.fact.bits) : "", root.tr("%1 Hz").arg(device.fact.rate)].filter(Boolean).join(" · ")
                value: device.modelData.isDefault ? root.tr("In use") : ""
                actions: [
                    ...(device.modelData.isDefault ? [] : [{ text: root.tr("Use"), run: () => side.picked(device.modelData.id) }]),
                    ...(side.kind === "out" ? [{ text: root.tr("Test"), off: root.sound?.testing, run: () => root.sound.test(device.modelData.id) }] : []),
                    ...(device.fact?.card ? [{ text: root.tr("Turn off"), run: () => root.sound.allow(device.fact.card, side.kind, false) }] : [])
                ]
            }
        }
        Repeater {
            model: (root.sound?.off ?? []).filter(d => d.kind === side.kind)

            Line {
                id: offLine

                required property var modelData

                kit: root.kit
                icon: side.kind === "out" ? "volume_off" : "mic_off"
                title: offLine.modelData.name
                sub: root.tr("Turned off")
                actions: [{ text: root.tr("Turn on"), run: () => root.sound.allow(offLine.modelData.card, side.kind, true) }]
            }
        }
        Line {
            kit: root.kit
            visible: side.devices.length === 0
            title: side.kind === "out" ? root.tr("No output device found") : root.tr("No input device found")
        }
        Level {
            kit: root.kit
            visible: side.devices.length > 0
            icon: side.kind === "out" ? (side.muted ? "volume_off" : "volume_up") : side.muted ? "mic_off" : "mic"
            title: root.tr("Volume")
            level: side.level
            onMoved: v => side.moved(v)
        }
        Toggle {
            kit: root.kit
            visible: side.devices.length > 0
            title: root.tr("Mute")
            on: side.muted
            onMoved: side.muteMoved()
        }
        Level {
            kit: root.kit
            visible: Boolean(side.fact?.balances)
            icon: "tune"
            title: root.tr("Balance, left to right")
            level: ((side.fact?.balance ?? 0) + 1) / 2
            onMoved: v => root.sound.setBalance(side.chosen.id, Math.abs(v - 0.5) < 0.03 ? 0 : v * 2 - 1)
        }
    }
}
