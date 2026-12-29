// SPDX-License-Identifier: GPL-3.0-or-later
// Settings of Notepad: font and word wrap. Light or dark follows the desktop
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rectangle {
    id: root

    property var ui: null

    visible: false
    color: ui.base

    MouseArea {
        anchors.fill: parent
        onWheel: event => event.accepted = true
    }

    component Card: Rectangle {
        property string label: ""

        width: parent.width
        height: 56
        radius: 4
        color: root.ui.content
        border.color: root.ui.line

        Words {
            x: 20
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            size: 14
            text: parent.label
        }
    }

    IconButton {
        x: 8
        y: 8
        ui: root.ui
        iconName: "back"
        onClicked: {
            root.visible = false;
            root.ui.area.forceActiveFocus();
        }
    }

    Column {
        x: 56
        y: 6
        width: Math.min(760, parent.width - 112)
        spacing: 4

        Words {
            ui: root.ui
            size: 28
            strong: true
            text: root.ui.tr("Settings")
        }

        Words {
            topPadding: 16
            bottomPadding: 4
            ui: root.ui
            size: 14
            strong: true
            text: root.ui.tr("Text formatting")
        }

        Card {
            label: root.ui.tr("Family")

            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                arrow: true
                text: root.ui.options.font || root.ui.mono
                onClicked: fonts.visible = !fonts.visible
            }
        }

        Rectangle {
            id: fonts

            visible: false
            width: parent.width
            height: 180
            radius: 4
            color: root.ui.menu
            border.color: root.ui.stroke

            ListView {
                anchors.fill: parent
                anchors.margins: 4
                clip: true
                model: fonts.visible ? Qt.fontFamilies() : []

                delegate: Rectangle {
                    id: family

                    required property string modelData

                    width: ListView.view.width
                    height: 32
                    radius: 4
                    color: familyMouse.containsMouse ? root.ui.hover : "transparent"

                    Text {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.ui.text
                        font.family: family.modelData
                        font.pixelSize: 14
                        text: family.modelData
                    }

                    MouseArea {
                        id: familyMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.ui.options.font = family.modelData;
                            root.ui.options.save();
                            fonts.visible = false;
                        }
                    }
                }
            }
        }

        Card {
            label: root.ui.tr("Size")

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: [["subtract", -1], ["", 0], ["add", 1]]

                    IconButton {
                        required property var modelData

                        ui: root.ui
                        width: 40
                        iconSize: 12
                        iconName: modelData[0]
                        text: modelData[1] ? "" : root.ui.options.size
                        onClicked: {
                            root.ui.options.size = Math.max(6, Math.min(72, root.ui.options.size + modelData[1]));
                            root.ui.options.save();
                        }
                    }
                }
            }
        }

        Card {
            label: root.ui.tr("Word wrap")

            Switcher {
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                on: root.ui.options.wrap
                onToggled: {
                    root.ui.options.wrap = !root.ui.options.wrap;
                    root.ui.options.save();
                }
            }
        }
    }
}
