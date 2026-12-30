// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// Settings: swipes up and down, and hot corners. The same in every style
Column {
    id: root

    readonly property var touch: SettingsKit.services.touch
    readonly property var names: root.touch.actions.map(a => ({ id: a.id, name: Tr.tr(a.name) }))

    spacing: 6

    // Three or four fingers that move the way the swipe goes
    component Fingers: Rectangle {
        id: pad

        property int count: 3
        property bool up: true
        property real way: 0

        width: 92
        height: 60
        radius: Look.small
        color: Look.field
        border.width: 1
        border.color: Look.fieldLine
        clip: true

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: pad.up ? 38 - pad.way * 28 : 10 + pad.way * 28
            spacing: 5

            Repeater {
                model: pad.count

                Rectangle {
                    width: 12
                    height: 12
                    radius: 6
                    color: Look.button
                }
            }
        }
        SequentialAnimation on way {
            running: pad.visible
            loops: 3

            NumberAnimation {
                from: 0
                to: 1
                duration: 700
                easing.type: Easing.InOutCubic
            }
            PauseAnimation {
                duration: 500
            }
        }
        MouseArea {
            anchors.fill: parent
        }
    }

    LookText {
        text: Tr.tr("Swipes on the touchpad")
    }
    Repeater {
        model: [
            { id: "3up", count: 3, up: true, title: Tr.tr("Three fingers up") },
            { id: "3down", count: 3, up: false, title: Tr.tr("Three fingers down") },
            { id: "4up", count: 4, up: true, title: Tr.tr("Four fingers up") },
            { id: "4down", count: 4, up: false, title: Tr.tr("Four fingers down") }
        ]

        Row {
            id: swipe

            required property var modelData

            spacing: 10

            Fingers {
                count: swipe.modelData.count
                up: swipe.modelData.up
            }
            LookPick {
                y: 6
                width: root.width - 102
                title: swipe.modelData.title
                options: root.names
                value: root.touch.swipes[swipe.modelData.id] ?? ""
                empty: Tr.tr("As the desktop has it")
                onPicked: id => root.touch.setSwipe(swipe.modelData.id, id)
            }
        }
    }
    LookText {
        width: parent.width
        soft: true
        font.pixelSize: Look.subText
        text: Tr.tr("Left and right are on the page Touchpad.")
    }
    LookText {
        topPadding: 14
        text: Tr.tr("Hot corners")
    }
    Row {
        spacing: 16

        // The screen; press a corner to choose what it does
        Rectangle {
            id: screen

            property string corner: "topleft"

            width: 220
            height: 128
            radius: Look.small
            color: Look.field
            border.width: 2
            border.color: Look.subfg

            Repeater {
                model: ["topleft", "topright", "bottomleft", "bottomright"]

                Rectangle {
                    required property string modelData
                    readonly property bool used: (root.touch.corners[modelData] ?? "none") !== "none"

                    x: modelData.endsWith("left") ? 6 : screen.width - 34
                    y: modelData.startsWith("top") ? 6 : screen.height - 34
                    width: 28
                    height: 28
                    radius: 14
                    color: used ? Look.accent : "transparent"
                    border.width: screen.corner === modelData ? 3 : 1
                    border.color: screen.corner === modelData ? Look.fg : Look.subfg

                    MouseArea {
                        anchors.fill: parent
                        onClicked: screen.corner = parent.modelData
                    }
                }
            }
        }
        Column {
            width: root.width - 236
            spacing: 6

            LookPick {
                width: parent.width
                title: ({ topleft: Tr.tr("Upper left"), topright: Tr.tr("Upper right"), bottomleft: Tr.tr("Lower left"), bottomright: Tr.tr("Lower right") })[screen.corner]
                options: root.names
                value: root.touch.corners[screen.corner] ?? "none"
                onPicked: id => root.touch.setCorner(screen.corner, id)
            }
            LookPick {
                width: parent.width
                title: Tr.tr("The mouse stays there for")
                options: [{ id: "100", name: Tr.tr("a moment") }, { id: "300", name: Tr.tr("a third of a second") }, { id: "800", name: Tr.tr("almost a second") }]
                value: String(root.touch.wait)
                onPicked: id => root.touch.save({ wait: Number(id) })
            }
        }
    }
}
