// SPDX-License-Identifier: GPL-3.0-or-later
// ContentDialog of WinUI: title, words, whatever is inside, the blue answer and Cancel. Keeps the keyboard inside
import QtQuick
import "kit" as Kit
import "parts" as Parts

FocusScope {
    id: root

    property var ui: null
    property bool shown: false
    property string title: ""
    property string words: ""
    property string accept: ""
    property string cancel: ""
    property int wide: 440
    property bool risky: false              // Enter does not say yes
    default property alias inside: inside.data
    signal answered(yes: bool)

    anchors.fill: parent
    visible: shown
    // Later: the words of this question may still be on their way
    onShownChanged: if (shown) Qt.callLater(root.take)

    function take(): void {
        if (root.shown)
            (root.accept && !root.risky ? yes : no).forceActiveFocus();
    }

    Accessible.role: Accessible.Dialog
    Accessible.name: `${title} ${words}`
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.answered(false);
        event.accepted = true; // nothing reaches the window behind
    }

    Rectangle {
        anchors.fill: parent
        color: "#4d000000"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(root.wide, parent.width - 32)
        height: content.height + 48 + 80
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke

        Column {
            id: content

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 12

            Kit.Words {
                width: parent.width
                ui: root.ui
                size: 20
                strong: true
                wrapMode: Text.Wrap
                maximumLineCount: 3
                text: root.title
            }

            Kit.Words {
                visible: text !== ""
                width: parent.width
                ui: root.ui
                size: 14
                wrapMode: Text.Wrap
                maximumLineCount: 10
                text: root.words
            }

            Column {
                id: inside

                width: parent.width
                spacing: 10
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            x: 1
            width: parent.width - 2
            height: 79
            bottomLeftRadius: 8
            bottomRightRadius: 8
            color: root.ui.base

            Row {
                id: answers

                readonly property real each: (width - (yes.visible ? spacing : 0)) / (yes.visible ? 2 : 1)

                x: 24
                y: 24
                width: parent.width - 48
                spacing: 8

                Parts.PushButton {
                    id: yes

                    visible: root.accept !== ""
                    width: answers.each
                    ui: root.ui
                    accent: true
                    text: root.accept
                    KeyNavigation.right: no
                    onClicked: root.answered(true)
                }

                Parts.PushButton {
                    id: no

                    width: answers.each
                    ui: root.ui
                    text: root.cancel
                    KeyNavigation.left: yes
                    onClicked: root.answered(false)
                }
            }
        }
    }
}
