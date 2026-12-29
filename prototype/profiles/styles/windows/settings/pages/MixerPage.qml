// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var audio: root.services?.audio ?? null
    readonly property var outputs: root.audio?.sinks ?? []
    readonly property var inputs: root.audio?.sources ?? []
    readonly property var streams: root.audio?.streams ?? []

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
        text: root.tr("Apps")
    }
    Repeater {
        // By number: the row stays while its volume is dragged
        model: root.streams.length

        AppRow {
            id: row

            required property int index
            readonly property var stream: root.streams[row.index] ?? null

            page: root
            picture: root.services?.apps?.iconForAny([row.stream?.name ?? ""]) ?? ""
            title: row.stream?.name ?? ""
            edge: 0

            MenuButton {
                anchors.verticalCenter: parent.verticalCenter
                page: root
                icon: row.stream?.muted ? "volume_off" : "volume_up"
                onPicked: root.audio.toggleStreamMute(row.stream.id)
            }
            LevelRow {
                page: root
                width: Math.round(root.width * 0.55)
                drawCard: false
                enabled: !row.stream?.muted
                level: row.stream?.volume ?? 0
                onMoved: v => root.audio.setStreamVolume(row.stream.id, v)
            }
        }
    }
    Label {
        page: root
        visible: root.streams.length === 0
        soft: true
        text: root.tr("No app is playing")
    }
}
