// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var audio: root.w.services.audio
    readonly property var streams: root.audio?.streams ?? []

    component Line: Item {
        id: line

        property string name: ""
        property real value: 0
        property bool muted: false

        signal turned(value: real)
        signal hushed()

        width: root.width
        height: 42

        Btn {
            anchors.verticalCenter: parent.verticalCenter
            icon: line.muted ? "volume_off" : "volume_up"
            onClicked: line.hushed()
        }
        Txt {
            x: 36
            width: parent.width - 80
            text: line.name
        }
        Txt {
            anchors.right: parent.right
            sub: true
            text: `${Math.round(line.value * 100)} %`
        }
        Slide {
            x: 36
            y: 20
            width: parent.width - x
            opacity: line.muted ? 0.5 : 1
            value: line.value
            onMoved: value => line.turned(value)
        }
    }

    Line {
        name: root.audio?.sinks?.find(s => s.active || s.isDefault)?.name || root.w.tr("All sounds")
        value: root.audio?.volume ?? 0
        muted: root.audio?.muted ?? false
        onTurned: value => root.audio.setVolume(value)
        onHushed: root.audio.toggleMute()
    }

    Rows {
        anchors.fill: parent
        anchors.topMargin: 48
        model: root.streams.length

        delegate: Line {
            required property int index
            readonly property var stream: root.streams[index]

            name: stream?.name ?? ""
            value: stream?.volume ?? 0
            muted: stream?.muted ?? false
            onTurned: value => root.audio.setStreamVolume(stream.id, value)
            onHushed: root.audio.toggleStreamMute(stream.id)
        }

        Txt {
            anchors.centerIn: parent
            visible: root.streams.length === 0
            sub: true
            text: root.w.tr("No program is playing sound")
        }
    }
}
