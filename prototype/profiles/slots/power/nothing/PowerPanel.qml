// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/power/Power.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

PowerContent {
    id: root

    required property ShellScreen screen
    property bool counted: false

    readonly property int uptimeMinutes: Math.floor((root.services.system?.uptimeSeconds ?? 0) / 60)
    readonly property string uptimeText: root.hoursAndMinutes(root.uptimeMinutes)
    readonly property int windows: root.services.wm?.toplevels?.length ?? 0

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function count(on: bool): void {
        if (on === root.counted)
            return;
        root.counted = on;
        root.services.system?.setUptimeActive(on);
    }

    function hoursAndMinutes(minutes: int): string {
        return `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
    }

    motion: way
    choices: root.services.session.offers(["lock", "suspend", "screenOff", "poweroff", "reboot", "logout", "switchUser", "taskManager"])
    otherKeys: ({ [Qt.Key_K]: Qt.Key_Up, [Qt.Key_J]: Qt.Key_Down })
    onVisibleChanged: root.count(root.visible)
    Component.onCompleted: root.count(root.visible)
    Component.onDestruction: root.count(false)

    PanelMotion {
        id: way
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.fade(Theme.bg, 0.96)
        opacity: way.fade
    }

    Stage {
        id: stage

        readonly property bool upright: stage.height > stage.width
        readonly property real start: stage.upright ? 90 : 240

        screen: root.screen
        opacity: way.fade
        enabled: root.open

        Column {
            id: list

            readonly property real room: (stage.upright ? stage.width - 60 : dial.x - 60) - stage.start - 60

            x: stage.start
            y: stage.upright ? 200 : (stage.height - height) / 2
            spacing: 26

            Repeater {
                model: root.choices

                Row {
                    id: item

                    required property var modelData
                    required property int index
                    readonly property bool on: root.index === item.index

                    spacing: 30

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: item.on
                        width: 30
                        height: 30
                        radius: 15
                        color: Theme.accent
                    }

                    Item {
                        width: word.implicitWidth * word.scale
                        height: item.on ? 150 : 62

                        Behavior on height { Glide {} }

                        Num {
                            id: word

                            anchors.verticalCenter: parent.verticalCenter
                            text: item.modelData.text.toUpperCase()
                            font.pixelSize: 168
                            transformOrigin: Item.Left
                            scale: Math.min(list.room / Math.max(1, word.implicitWidth), item.on ? 1 : 66 / 168)
                            color: item.on ? Theme.fg : Theme.grey

                            Behavior on scale { Glide {} }
                            Behavior on color { ColorAnimation { duration: Theme.t } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: root.index = item.index
                            onClicked: {
                                root.index = item.index;
                                root.take(item.modelData);
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: dial

            x: stage.upright ? (stage.width - width) / 2 : stage.width - 200 - 460
            y: stage.upright ? stage.height - height - 220 : (stage.height - height) / 2
            width: 460
            height: 460

            Ring {
                anchors.fill: parent
                n: 60
                dot: 10
                f: Math.min(1, root.uptimeMinutes / 360)
            }

            Column {
                anchors.centerIn: parent

                Lb {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.tr("uptime")
                }

                Num {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: lead + 10
                    bottomPadding: lead + 10
                    text: root.uptimeText
                    font.pixelSize: root.uptimeText.length > 5 ? 84 : 110
                }

                Lb {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.windows === 1 ? root.tr("1 window open") : `${root.windows} ${root.tr("windows open")}`
                }
            }
        }

        Row {
            x: stage.start
            anchors { bottom: parent.bottom; bottomMargin: 70 }
            spacing: 34

            Lb { text: `↑↓ ${root.tr("select")}` }
            Lb { text: `↵ ${root.tr("confirm")}` }
            Lb { text: `esc ${root.tr("cancel")}` }
        }
    }
}
