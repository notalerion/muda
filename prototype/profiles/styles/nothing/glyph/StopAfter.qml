// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Controls.qml and Pick.qml
// "Stop after" with its times in one line; while it runs what is left, a press takes it back. services.media.stopAfter does it
pragma ComponentBehavior: Bound

import QtQuick

Flow {
    id: root

    readonly property var stop: Theme.services?.media?.stopAfter ?? null
    property var times: []

    function look(): void {
        root.times = root.visible && !root.stop.on ? root.stop.choices() : [];
    }

    visible: root.stop?.offered ?? false
    spacing: 12
    onVisibleChanged: root.look()
    Component.onCompleted: root.look()

    Connections {
        target: root.stop

        function onOnChanged(): void {
            root.look();
        }
    }

    Connections {
        target: Theme.services?.media ?? null

        function onLengthChanged(): void {
            root.look();
        }

        function onPlayingChanged(): void {
            root.look();
        }
    }

    Lb {
        px: 11
        text: root.stop?.status ?? ""
        color: root.stop?.on ? Theme.fg : Theme.grey
    }

    Icon {
        visible: root.stop?.on ?? false
        text: "\u{F0156}"
        font.pixelSize: 14

        Tap {
            anchors.margins: -5
            onTapped: root.stop.cancel()
        }
    }

    Repeater {
        model: root.times

        Lb {
            id: time

            required property var modelData

            px: 11
            text: time.modelData.brief
            color: Theme.fg

            Tap {
                anchors.margins: -5
                radius: 8
                onTapped: root.stop.choose(time.modelData.value)
            }
        }
    }
}
