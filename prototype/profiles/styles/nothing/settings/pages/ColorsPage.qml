// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var service: root.services?.accent ?? null
    readonly property string accent: String(root.service?.value ?? "#d71921").toLowerCase()
    readonly property var colors: root.kit?.accentColors ?? []
    readonly property bool own: !root.service?.automatic && !root.colors.includes(root.accent)

    spacing: 18

    // The slider shows each step at once and writes when it rests
    property int wanted: 0
    Timer {
        id: settle

        interval: 500
        onTriggered: root.service.setTint(root.wanted)
    }

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Group {
        kit: root.kit
        title: root.tr("Accent color")

        Item {
            width: parent?.width ?? 0
            height: 92

            Row {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Repeater {
                    model: root.colors

                    // A dot; the chosen one has a ring
                    Rectangle {
                        id: dot

                        required property string modelData
                        readonly property bool chosen: !root.service?.automatic && dot.modelData === root.accent

                        width: 52
                        height: 52
                        radius: 26
                        color: "transparent"
                        border.width: dot.chosen || area.containsMouse ? 2 : 0
                        border.color: (dot.chosen ? root.kit?.fg : root.kit?.mutedFg) ?? "#f2f2f2"

                        Rectangle {
                            anchors.centerIn: parent
                            width: 38
                            height: 38
                            radius: 19
                            color: dot.modelData
                        }
                        Tap {
                            id: area

                            anchors.fill: parent
                            out: 4 // The chosen one has such a ring already
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.service.pick(dot.modelData)
                        }
                    }
                }
            }
        }
        Toggle {
            kit: root.kit
            title: root.tr("From the wallpaper")
            sub: root.tr("The strongest color of the picture")
            on: Boolean(root.service?.automatic)
            onMoved: v => root.service.setAutomatic(v)
        }
        Level {
            kit: root.kit
            icon: "palette"
            title: root.tr("Tint")
            level: (root.service?.tint ?? 0) / 100
            onMoved: v => {
                root.wanted = Math.round(v * 100);
                root.service.previewTint(root.wanted);
                settle.restart();
            }
        }
        Item {
            width: parent?.width ?? 0
            height: 58

            Text {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: root.tr("Own color")
                color: root.kit?.fg ?? "#f2f2f2"
                font.family: root.kit?.fontFamily ?? "Space Grotesk"
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    radius: 7
                    visible: root.own
                    color: root.accent
                }
                Rectangle {
                    width: 116
                    height: 30
                    radius: 15
                    color: root.kit?.inputBg ?? "#0a0a0a"
                    border.width: 1
                    border.color: (!hex.valid ? root.kit?.danger : hex.activeFocus ? root.kit?.inputFocusBorder : root.kit?.inputBorder) ?? "#2a2a2a"

                    TextInput {
                        id: hex

                        activeFocusOnTab: true
                        readonly property bool valid: /^#[0-9a-f]{6}$/i.test(hex.text)

                        anchors.fill: parent
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        text: root.accent
                        maximumLength: 7
                        selectByMouse: true
                        color: root.kit?.fg ?? "#f2f2f2"
                        selectionColor: root.kit?.accent ?? "#d71921"
                        font.family: root.kit?.monoFont ?? "Space Mono"
                        font.pixelSize: 12
                        onAccepted: {
                            if (hex.valid)
                                root.service.pick(hex.text);
                        }
                    }
                }
                Pill {
                    kit: root.kit
                    text: root.tr("Apply")
                    enabled: hex.valid && hex.text.toLowerCase() !== root.accent
                    onClicked: hex.accepted()
                }
            }
        }
        Line {
            kit: root.kit
            title: root.tr("Reset")
            sub: root.tr("The color this style comes with")
            actions: [
                {
                    text: root.tr("Reset"),
                    off: !root.service?.changed && !(root.service?.tint > 0),
                    run: () => root.service.reset()
                }
            ]
        }
    }
}
