// SPDX-License-Identifier: GPL-3.0-or-later
// The question before something that takes more down with it. Escape and the first button leave everything as it is.
import QtQuick

FocusScope {
    id: root

    property var model: null
    property var look: null
    property var asked: null            // stays while it fades
    readonly property var now: model.asking

    onNowChanged: {
        if (!now)
            return;
        asked = now;
        cancel.forceActiveFocus();
    }

    visible: opacity > 0
    opacity: now ? 1 : 0
    Keys.onEscapePressed: root.model.answer(false)

    Behavior on opacity {
        NumberAnimation {
            duration: 150
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#80000000"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.model.answer(false)
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 48)
        height: words.height + 48
        radius: 28
        scale: root.now ? 1 : 0.95
        color: root.look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1")
        Accessible.role: Accessible.AlertMessage
        Accessible.name: `${root.asked?.title ?? ""} ${root.asked?.body ?? ""}`

        Behavior on scale {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: words

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 16

            Symbol {
                width: parent.width
                size: 28
                fill: 1
                color: root.look.bad
                text: "warning"
            }

            Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                look: root.look
                font.pixelSize: 22
                text: root.asked?.title ?? ""
            }

            Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                look: root.look
                color: root.look.dim
                text: root.asked?.body ?? ""
            }

            Row {
                anchors.right: parent.right
                spacing: 8

                Press {
                    id: cancel

                    focus: true
                    look: root.look
                    text: root.model.tr("Cancel")
                    KeyNavigation.tab: accept
                    onClicked: root.model.answer(false)
                }

                Press {
                    id: accept

                    look: root.look
                    filled: true
                    back: root.look.bad
                    ink: root.look.tone("onError", "#690005", "#ffffff")
                    text: root.asked?.accept ?? ""
                    KeyNavigation.tab: cancel
                    onClicked: root.model.answer(true)
                }
            }
        }
    }
}
