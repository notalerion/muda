// SPDX-License-Identifier: GPL-3.0-or-later
// The last length stays for the next time. Ringing: engine/Alarms.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var engine: root.w.engine.alarms
    readonly property var one: root.w.store.list?.[0] ?? ({ id: "one", label: "", length: 300, left: 300, end: 0 })
    readonly property bool running: root.one.end > 0
    property real now: Date.now()
    readonly property real rest: root.running ? Math.max(0, (root.one.end - root.now) / 1000) : root.one.left
    readonly property bool fresh: !root.running && root.one.left === root.one.length

    function put(what: var): void {
        root.w.save({ list: [Object.assign({}, root.one, what)] });
    }

    function length(seconds: int): void {
        const s = Math.max(60, Math.min(86340, seconds));
        root.put({ length: s, left: s, end: 0 });
    }

    function text(seconds: real): string {
        const s = Math.ceil(seconds), h = Math.floor(s / 3600);
        return (h > 0 ? `${h}:` : "") + `${String(Math.floor(s / 60) % 60).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
    }

    Timer {
        running: root.w.live && root.running
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now();
            interval = Math.max(0, root.one.end - root.now) % 1000 + 20;
        }
    }

    Component.onCompleted: {
        if (!root.w.trial)
            root.engine.askOnce();
    }

    readonly property int outputs: root.w.live && !root.w.trial ? root.w.engine.services?.audio?.sinks.length ?? 0 : -1

    onOutputsChanged: {
        if (root.outputs >= 0)
            root.engine.askWhetherHeard();
    }

    component Limits: Txt {
        visible: text !== ""
        width: root.width
        horizontalAlignment: Text.AlignHCenter
        sub: true
        font.pixelSize: 10
        text: !root.engine.heard ? root.w.tr("No sound output: it is only shown") : !root.engine.wakes ? root.w.tr("Rings only while the computer is on") : ""
    }

    component Keys: Row {
        spacing: 6

        Btn {
            main: true
            icon: root.running ? "pause" : "play_arrow"
            text: root.running ? root.w.tr("Pause") : root.w.tr("Start")
            onClicked: root.running ? root.put({ left: Math.max(1, (root.one.end - Date.now()) / 1000), end: 0 }) : root.put({ end: Date.now() + root.one.left * 1000 })
        }
        Btn {
            visible: !root.fresh
            icon: "restart_alt"
            hint: root.w.tr("Reset")
            onClicked: root.put({ left: root.one.length, end: 0 })
        }
        Btn {
            visible: root.fresh
            icon: "remove"
            onClicked: root.length(root.one.length - (root.one.length > 600 ? 300 : 60))
        }
        Btn {
            visible: root.fresh
            icon: "add"
            onClicked: root.length(root.one.length + (root.one.length >= 600 ? 300 : 60))
        }
    }

    Column {
        visible: root.w.small
        anchors.centerIn: parent
        spacing: 4

        Num {
            anchors.horizontalCenter: parent.horizontalCenter
            px: 38
            text: root.text(root.rest)
        }
        Keys {
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Limits {
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    Column {
        visible: !root.w.small
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10

        Ring {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.engine.wakes && root.engine.heard ? 148 : 124
            value: root.rest / root.one.length

            Num {
                anchors.centerIn: parent
                px: 30
                text: root.text(root.rest)
            }
        }
        Keys {
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 4

            Repeater {
                model: [1, 5, 10, 25, 60]

                delegate: Btn {
                    required property int modelData

                    enabled: !root.running
                    text: modelData
                    on: root.one.length === modelData * 60
                    onClicked: root.length(modelData * 60)
                }
            }
        }
        Limits {
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }
}
