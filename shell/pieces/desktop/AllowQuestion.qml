// SPDX-License-Identifier: GPL-3.0-or-later
// "May this program use the camera?" All words but the buttons come from outside and are only shown.
// New: looked at TrustQuestion.qml. No button is chosen at first: Enter typed for another window must not answer.
import QtQuick

Question {
    id: root

    required property var asked

    signal answered(yes: bool)

    title: root.asked.title || root.tr("Allow this program?")
    actions: [
        { label: root.tr("Do not allow"), run: () => root.answered(false) },
        { label: root.tr("Allow"), run: () => root.answered(true) }
    ]

    Column {
        width: parent.width
        spacing: 12

        Rectangle {
            width: parent.width
            height: 56
            radius: root.skin.plateRadius
            color: root.skin.foot
            border.width: 1
            border.color: root.skin.cardBorder

            Image {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                height: 32
                sourceSize: Qt.size(64, 64)
                source: root.asked.program.icon
                fillMode: Image.PreserveAspectFit
            }

            Column {
                x: 56
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 68

                Line {
                    text: root.asked.program.name || root.tr("A program on this computer")
                    wrapMode: Text.NoWrap
                }

                Line {
                    visible: text !== "" && root.asked.program.name !== text
                    text: root.asked.program.id
                    wrapMode: Text.NoWrap
                    font.pixelSize: 12
                    color: root.skin.soft
                }
            }
        }

        Line {
            visible: text !== ""
            text: root.asked.reason
        }

        Line {
            visible: text !== ""
            text: root.asked.note
            font.pixelSize: 12
            color: root.skin.soft
        }
    }

    component Line: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        elide: Text.ElideRight
        font.family: root.skin.font
        font.pixelSize: 14
        color: root.skin.fg
    }
}
