// SPDX-License-Identifier: GPL-3.0-or-later
// Only the start is kept, so it goes on with the board closed and needs nothing for it
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property real start: root.w.store.start ?? 0
    readonly property real kept: root.w.store.kept ?? 0
    readonly property var laps: root.w.store.laps ?? []
    property real now: Date.now()
    readonly property real time: root.kept + (root.start > 0 ? Math.max(0, root.now - root.start) : 0)

    function text(ms: real): string {
        const s = Math.floor(ms / 1000), h = Math.floor(s / 3600);
        return (h > 0 ? `${h}:` : "") + `${String(Math.floor(s / 60) % 60).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}.${Math.floor(ms / 100) % 10}`;
    }

    Timer {
        running: root.w.live && root.start > 0
        interval: 100
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    Num {
        id: big

        anchors.horizontalCenter: parent.horizontalCenter
        px: root.w.small ? 38 : 44
        text: root.text(root.time)
    }

    Row {
        id: keys

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: big.bottom
        anchors.topMargin: 6
        spacing: 6

        Btn {
            main: true
            icon: root.start > 0 ? "pause" : "play_arrow"
            text: root.start > 0 ? root.w.tr("Pause") : root.w.tr("Start")
            onClicked: root.start > 0 ? root.w.save({ start: 0, kept: root.kept + Date.now() - root.start, laps: root.laps }) : root.w.save({ start: Date.now(), kept: root.kept, laps: root.laps })
        }
        Btn {
            visible: root.start > 0
            icon: "flag"
            text: root.laps.length > 0 ? String(root.laps.length) : ""
            hint: root.w.tr("Lap")
            onClicked: root.w.save({ start: root.start, kept: root.kept, laps: [root.kept + Date.now() - root.start, ...root.laps].slice(0, 200) })
        }
        Btn {
            visible: root.start === 0 && root.kept > 0
            icon: "restart_alt"
            hint: root.w.tr("Reset")
            onClicked: root.w.save({ start: 0, kept: 0, laps: [] })
        }
    }

    Rows {
        visible: !root.w.small
        anchors.fill: parent
        anchors.topMargin: 102
        model: root.laps

        delegate: Item {
            id: lap

            required property var modelData
            required property int index

            width: ListView.view.width
            height: 26

            Txt {
                height: parent.height
                sub: true
                text: root.w.tr("Lap %1").arg(root.laps.length - lap.index)
            }
            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                height: parent.height
                text: "+" + root.text(lap.modelData - (root.laps[lap.index + 1] ?? 0))
            }
            Txt {
                anchors.right: parent.right
                height: parent.height
                strong: true
                text: root.text(lap.modelData)
            }
        }
    }
}
