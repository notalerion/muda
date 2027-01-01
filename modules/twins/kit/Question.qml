// SPDX-License-Identifier: GPL-3.0-or-later
// Question in the middle of the window, over a dimmed background. ask({ title, body, prompt,
// answers: [[text, action], ...] }): the first answer is the blue one and Enter, unless `enter`
// names another; Tab and the arrows go to the others; the last one is Escape.
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property var ui: null
    property var asked: null
    property int at: 0
    property alias input: field.text
    readonly property int corner: ui?.corner ?? 8

    function ask(what: var): void {
        root.asked = what;
        root.at = what.enter ?? 0;
        field.text = what.value ?? "";
        box.forceActiveFocus();
        if (what.prompt) {
            field.forceActiveFocus();
            field.selectAll();
        }
    }

    function move(by: int): void {
        const count = root.asked?.answers.length ?? 1;
        root.at = (root.at + by + count) % count;
    }

    function answer(index: int): void {
        const act = root.asked?.answers[index]?.[1];
        const value = field.text;
        root.asked = null;
        act?.(value);
    }

    anchors.fill: parent
    visible: asked !== null
    color: "#4d000000"
    Keys.onPressed: event => event.accepted = root.asked !== null

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: Math.min(440, parent.width - 32)
        height: words.height + 48 + 80
        radius: root.corner
        color: root.ui.menu
        border.color: root.ui.stroke
        Keys.onEscapePressed: root.answer(root.asked.answers.length - 1)
        Keys.onReturnPressed: event => event.isAutoRepeat || root.answer(root.at)
        Keys.onEnterPressed: event => event.isAutoRepeat || root.answer(root.at)
        Keys.onTabPressed: root.move(1)
        Keys.onRightPressed: root.move(1)
        Keys.onBacktabPressed: root.move(-1)
        Keys.onLeftPressed: root.move(-1)

        Column {
            id: words

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 12

            Words {
                width: parent.width
                ui: root.ui
                size: 20
                strong: true
                wrapMode: Text.Wrap
                text: root.asked?.title ?? ""
            }

            Words {
                width: parent.width
                visible: text !== ""
                ui: root.ui
                size: 14
                wrapMode: Text.Wrap
                text: root.asked?.body ?? ""
            }

            Rectangle {
                visible: (root.asked?.prompt ?? "") !== ""
                width: parent.width
                height: 32
                radius: root.corner / 2
                color: root.ui.control
                border.color: root.ui.stroke

                TextInput {
                    id: field

                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.leftMargin: root.corner / 2 + 4
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: root.ui.text
                    selectionColor: root.ui.accentColor
                    selectedTextColor: root.ui.accentInk
                    font.family: root.ui.font
                    font.pixelSize: 14

                    HoverHandler {
                        cursorShape: Qt.IBeamCursor
                    }
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 80
            bottomLeftRadius: root.corner
            bottomRightRadius: root.corner
            color: root.ui.base

            Row {
                x: 24
                y: 24
                spacing: 8

                Repeater {
                    model: root.asked?.answers ?? []

                    Rectangle {
                        id: button

                        required property var modelData
                        required property int index
                        readonly property bool first: index === 0

                        width: (box.width - 48 - 8 * (root.asked.answers.length - 1)) / root.asked.answers.length
                        height: 32
                        radius: root.corner / 2
                        color: first ? root.ui.accentColor : root.ui.control
                        border.width: index === root.at && root.asked.answers.length > 1 ? 2 : 1
                        border.color: index === root.at && root.asked.answers.length > 1 ? root.ui.text : first ? color : root.ui.stroke
                        opacity: answerMouse.pressed ? 0.8 : answerMouse.containsMouse ? 0.9 : 1

                        Words {
                            anchors.centerIn: parent
                            ui: root.ui
                            size: 14
                            text: button.modelData[0]
                            color: button.first ? root.ui.accentInk : root.ui.text
                        }

                        MouseArea {
                            id: answerMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.answer(button.index)
                        }
                    }
                }
            }
        }
    }
}
