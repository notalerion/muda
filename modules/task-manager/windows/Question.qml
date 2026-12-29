// SPDX-License-Identifier: GPL-3.0-or-later
// Question in the middle of the window, over a dimmed background
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property var ui: null
    property bool shown: false
    property string title: ""
    property string body: ""
    property string prompt: ""
    property string accept: ""
    property alias input: field.text
    signal accepted
    signal cancelled

    anchors.fill: parent
    visible: opacity > 0
    opacity: shown ? 1 : 0
    color: ui.dark ? "#4d000000" : "#4d000000"
    onShownChanged: {
        if (!shown)
            ui.forceActiveFocus();
        else if (prompt)
            field.focusInput();
        else
            box.forceActiveFocus();
    }

    Behavior on opacity {
        NumberAnimation {
            duration: 120
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: Math.min(400, parent.width - 48)
        height: words.height + 48 + 80
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke
        Keys.onEscapePressed: root.cancelled()

        Column {
            id: words

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 12

            Words {
                ui: root.ui
                width: parent.width
                size: 20
                strong: true
                wrapMode: Text.Wrap
                maximumLineCount: 3
                text: root.title
            }

            Words {
                ui: root.ui
                width: parent.width
                size: 14
                wrapMode: Text.Wrap
                text: root.body
            }

            Row {
                visible: root.prompt !== ""
                width: parent.width
                spacing: 12

                Words {
                    id: promptLabel

                    ui: root.ui
                    size: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.prompt
                }

                Field {
                    id: field

                    ui: root.ui
                    width: parent.width - promptLabel.width - 12
                    onAccepted: root.accepted()
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 80
            bottomLeftRadius: 8
            bottomRightRadius: 8
            color: root.ui.dark ? "#202020" : "#f3f3f3"
            border.color: root.ui.stroke

            Row {
                x: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Repeater {
                    model: [root.accept, root.ui.monitor?.tr("Cancel") ?? ""]

                    Rectangle {
                        id: button

                        required property string modelData
                        required property int index
                        readonly property bool main: index === 0

                        width: (box.width - 56) / 2
                        height: 32
                        radius: 4
                        color: main ? Qt.darker(root.ui.accentColor, mouse.containsMouse ? 1.08 : 1) : root.ui.dark ? (mouse.containsMouse ? "#323232" : "#2d2d2d") : (mouse.containsMouse ? "#f6f6f6" : "#fdfdfd")
                        border.width: main ? 0 : 1
                        border.color: root.ui.stroke

                        Words {
                            anchors.centerIn: parent
                            ui: root.ui
                            size: 14
                            color: button.main ? (root.ui.dark ? "#000000" : "#ffffff") : root.ui.text
                            text: button.modelData
                        }

                        MouseArea {
                            id: mouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: button.main ? root.accepted() : root.cancelled()
                        }
                    }
                }
            }
        }
    }
}
