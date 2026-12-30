// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property date now: new Date()
    readonly property string heading: root.w.locale.toString(root.now, "dddd")
    readonly property string face: root.w.small && root.w.settings.face === "stack" ? "line" : root.w.settings.face ?? "line"
    readonly property string hours: root.w.settings.twelve ? String((root.now.getHours() + 11) % 12 + 1) : Qt.formatTime(root.now, "HH")
    readonly property string minutes: Qt.formatTime(root.now, "mm")
    readonly property real dateRoom: root.w.settings.date ? 24 : 0

    Timer {
        running: root.w.live
        triggeredOnStart: true
        repeat: true
        interval: 60000 - Date.now() % 60000 + 30
        onTriggered: {
            root.now = new Date();
            interval = 60000 - Date.now() % 60000 + 30;
        }
    }

    Item {
        width: parent.width
        height: parent.height - root.dateRoom

        Num {
            visible: root.face === "line"
            anchors.centerIn: parent
            px: 96
            text: `${root.hours}:${root.minutes}`
            // As large as the card lets it be
            scale: Math.min(1, parent.width / implicitWidth, parent.height / implicitHeight)
        }

        Column {
            visible: root.face === "stack"
            anchors.centerIn: parent
            spacing: -30

            Num {
                anchors.horizontalCenter: parent.horizontalCenter
                px: 112
                text: root.hours
            }
            Num {
                anchors.horizontalCenter: parent.horizontalCenter
                px: 112
                color: root.w.look.accent
                text: root.minutes
            }
        }

        Item {
            id: dial

            visible: root.face === "hands"
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width

            Repeater {
                model: 12

                delegate: Rectangle {
                    required property int index

                    x: dial.width / 2 - width / 2
                    width: index % 3 === 0 ? 4 : 2
                    height: dial.width * (index % 3 === 0 ? 0.08 : 0.05)
                    radius: width / 2
                    antialiasing: true
                    color: index % 3 === 0 ? root.w.look.fg : root.w.look.sub
                    transform: Rotation {
                        origin.x: width / 2
                        origin.y: dial.height / 2
                        angle: index * 30
                    }
                }
            }

            component Hand: Rectangle {
                property real long: 0.3
                property real angle: 0

                x: dial.width / 2 - width / 2
                y: dial.height / 2 - height
                height: dial.width * long
                radius: width / 2
                antialiasing: true
                transformOrigin: Item.Bottom
                rotation: angle
            }

            Hand {
                width: 6
                long: 0.26
                color: root.w.look.fg
                angle: (root.now.getHours() % 12 + root.now.getMinutes() / 60) * 30
            }
            Hand {
                width: 4
                long: 0.38
                color: root.w.look.accent
                angle: root.now.getMinutes() * 6
            }
        }
    }

    Txt {
        visible: root.w.settings.date === true
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        font.pixelSize: 15
        text: root.w.locale.toString(root.now, root.w.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM")
    }
}
