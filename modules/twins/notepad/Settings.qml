// SPDX-License-Identifier: GPL-3.0-or-later
// Settings of Notepad: font and word wrap. Light or dark follows the desktop
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rectangle {
    id: root

    property var ui: null

    function leave(): void {
        root.visible = false;
        root.ui.area?.forceActiveFocus();
    }

    visible: false
    color: ui.base
    onVisibleChanged: if (visible) Qt.callLater(() => root.forceActiveFocus())
    Keys.onEscapePressed: root.leave()
    Keys.onPressed: event => event.accepted = true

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
        onClicked: root.leave()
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

                delegate: ListRow {
                    id: family

                    required property string modelData

                    width: ListView.view.width
                    height: 32
                    ui: root.ui
                    onClicked: {
                        root.ui.set("font", modelData);
                        fonts.visible = false;
                    }

                    Text {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.ui.text
                        font.family: family.modelData
                        font.pixelSize: 14
                        text: family.modelData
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
                        onClicked: root.ui.set("size", Math.max(6, Math.min(72, root.ui.options.size + modelData[1])))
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
                onToggled: root.ui.set("wrap", !root.ui.options.wrap)
            }
        }
    }
}
