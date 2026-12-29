// SPDX-License-Identifier: GPL-3.0-or-later
// The same session as in the notification centre: services.notifications keeps it and switches do not disturb. Here is also the sum of the day
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var service: root.w.services.notifications
    readonly property real until: root.service?.focusUntil ?? 0
    readonly property bool running: root.until > root.now
    property real now: Date.now()
    readonly property int minutes: root.w.store.minutes ?? 25
    readonly property string today: Qt.formatDate(new Date(root.now), "yyyy-MM-dd")
    // Sessions of today: [start, planned end], cut when ended early
    readonly property var done: root.w.store.day === root.today ? root.w.store.done ?? [] : []
    readonly property int sum: root.done.reduce((all, [from, to]) => all + Math.max(0, Math.min(root.now, to) - from), 0) / 60000
    readonly property real rest: Math.max(0, root.until - root.now) / 1000

    function put(what: var): void {
        root.w.save(Object.assign({ minutes: root.minutes, day: root.today, done: root.done }, what));
    }

    function toggle(): void {
        const at = Date.now();
        if (root.running) {
            root.put({ done: root.done.map(([from, to]) => [from, Math.min(to, at)]) });
            root.service.endFocus();
        } else {
            root.put({ done: [...root.done, [at, at + root.minutes * 60000]] });
            root.service.startFocus(root.minutes);
        }
        root.now = at;
    }

    Timer {
        running: root.w.live
        interval: root.running ? 1000 : 60000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    readonly property string big: root.running ? `${Math.floor(root.rest / 60)}:${String(Math.floor(root.rest % 60)).padStart(2, "0")}` : `${root.minutes}`
    readonly property string goalText: root.w.tr("Today %1 of %2 min").arg(root.sum).arg(root.w.settings.goal)

    component Keys: Row {
        spacing: 6

        Btn {
            main: true
            icon: root.running ? "stop" : "play_arrow"
            text: root.running ? root.w.tr("End") : root.w.tr("Focus")
            onClicked: root.toggle()
        }
        Btn {
            visible: !root.running
            icon: "remove"
            onClicked: root.put({ minutes: Math.max(5, root.minutes - 5) })
        }
        Btn {
            visible: !root.running
            icon: "add"
            onClicked: root.put({ minutes: Math.min(240, root.minutes + 5) })
        }
    }

    Column {
        visible: root.w.small
        width: parent.width
        spacing: 6

        Item {
            width: parent.width
            height: 48

            Num {
                id: number

                anchors.verticalCenter: parent.verticalCenter
                px: 36
                text: root.big
            }
            Txt {
                anchors.left: number.right
                anchors.leftMargin: 6
                anchors.baseline: number.baseline
                visible: !root.running
                sub: true
                text: root.w.tr("min")
            }
            Keys {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Meter {
            width: parent.width
            value: root.sum / root.w.settings.goal
        }
        Txt {
            sub: true
            text: root.goalText
        }
    }

    Column {
        visible: !root.w.small
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10

        Ring {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 160
            line: 8
            value: root.running ? root.rest / 60 / root.minutes : root.sum / root.w.settings.goal

            Column {
                anchors.centerIn: parent

                Num {
                    anchors.horizontalCenter: parent.horizontalCenter
                    px: 36
                    text: root.big
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    sub: true
                    text: root.running ? root.w.tr("left") : root.w.tr("min")
                }
            }
        }
        Keys {
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            sub: true
            text: root.goalText
        }
    }
}
