// SPDX-License-Identifier: GPL-3.0-or-later
// The question before something that takes more down with it. Escape and the first button leave everything as it is.
import QtQuick

FocusScope {
    id: root

    property var model: null
    property var look: null
    property var asked: null            // stays while it fades
    readonly property var now: model.asking
    readonly property bool risky: asked?.risky ?? true

    onNowChanged: {
        if (!now)
            return;
        if (now.title !== asked?.title || opacity === 0)
            cancel.forceActiveFocus();
        asked = now;
    }

    visible: opacity > 0
    opacity: now ? 1 : 0
    Keys.onEscapePressed: root.model.answer(false)
    Keys.onPressed: event => event.accepted = Boolean(root.now)

    Behavior on opacity {
        NumberAnimation {
            duration: root.look.time(150)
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
                duration: root.look.time(200)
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
                color: root.risky ? root.look.bad : root.look.accentColor
                text: root.risky ? "warning" : "help"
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
                visible: text !== ""
                text: root.asked?.body ?? ""
            }

            Item {
                id: tick

                readonly property bool chosen: root.now?.chosen === true

                visible: option.text !== ""
                width: parent.width
                height: Math.max(40, option.implicitHeight + 12)
                activeFocusOnTab: true
                Accessible.role: Accessible.CheckBox
                Accessible.name: option.text
                Accessible.checked: chosen
                Keys.onSpacePressed: root.model.chooseOption(!chosen)
                KeyNavigation.tab: cancel

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: Qt.alpha(root.look.text, press.containsMouse ? 0.08 : 0)
                    border.width: tick.activeFocus ? 2 : 0
                    border.color: root.look.accentColor
                }

                Symbol {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22
                    fill: tick.chosen ? 1 : 0
                    color: tick.chosen ? root.look.accentColor : root.look.dim
                    text: tick.chosen ? "check_box" : "check_box_outline_blank"
                }

                Words {
                    id: option

                    x: 40
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 8
                    wrapMode: Text.Wrap
                    look: root.look
                    text: root.asked?.option ?? ""
                }

                MouseArea {
                    id: press

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.model.chooseOption(!tick.chosen)
                }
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
                    back: root.risky ? root.look.bad : root.look.accentColor
                    ink: root.risky ? root.look.tone("onError", "#690005", "#ffffff") : root.look.accentInk
                    text: root.asked?.accept ?? ""
                    KeyNavigation.tab: tick.visible ? tick : cancel
                    onClicked: root.model.answer(true)
                }
            }
        }
    }
}
