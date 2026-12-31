// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    required property var services
    readonly property var power: root.services.power
    readonly property var all: [
        { id: "power-saver", name: root.services.i18n.tr("eco"), force: 1 },
        { id: "balanced", name: root.services.i18n.tr("bal"), force: 2 },
        { id: "performance", name: root.services.i18n.tr("max"), force: 3 }
    ].filter(m => m.id !== "performance" || root.power.hasPerformanceProfile)
    readonly property int at: root.all.findIndex(m => m.id === root.power.profile)
    readonly property real cell: (width - 12) / root.all.length

    visible: root.power.hasProfiles
    height: 54
    radius: Theme.corner(27)
    color: Theme.tile("quick")

    Rectangle {
        visible: root.at >= 0
        x: 6 + root.cell * root.at
        y: 6
        width: root.cell
        height: parent.height - 12
        radius: height / 2
        color: Theme.fg

        Behavior on x { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
    }

    Repeater {
        model: root.all

        Item {
            id: mc

            required property int index
            required property var modelData
            readonly property bool on: root.at === mc.index

            x: 6 + root.cell * mc.index
            y: 6
            width: root.cell
            height: root.height - 12

            Row {
                anchors.centerIn: parent
                spacing: 10

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Repeater {
                        model: 4

                        Rectangle {
                            required property int index

                            anchors.bottom: parent.bottom
                            width: 4
                            height: 6 + index * 4
                            radius: 2
                            color: index <= mc.modelData.force ? (mc.on ? Theme.ink : Theme.fg) : (mc.on ? Theme.mute : Theme.s3)
                        }
                    }
                }

                Lb {
                    anchors.verticalCenter: parent.verticalCenter
                    text: mc.modelData.name
                    color: mc.on ? Theme.ink : Theme.grey
                }
            }

            Tap {
                onTapped: root.power.setProfile(mc.modelData.id)
            }
        }
    }
}
