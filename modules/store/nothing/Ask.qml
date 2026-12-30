// SPDX-License-Identifier: GPL-3.0-or-later
// The question before something important stops. Enter and Escape both mean no; yes has to be chosen.
import QtQuick
import "parts" as Parts
import "parts/parts" as Dots

Rectangle {
    id: root

    property var ui: null
    readonly property var asking: ui.model.asking
    signal done

    visible: asking !== null
    color: ui.dark ? "#b3000000" : "#66000000"
    onAskingChanged: {
        if (asking)
            (tick.activeFocus ? tick : no).forceActiveFocus();
        else
            root.done();
    }
    Keys.onEscapePressed: root.ui.model.answer(false)
    Accessible.role: Accessible.Dialog
    Accessible.name: asking ? `${asking.title} ${asking.body}` : ""

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(440, parent.width - 48)
        height: words.height + 112
        radius: 24
        color: root.ui.card
        border.color: root.ui.line

        Column {
            id: words

            x: 24
            y: 28
            width: parent.width - 48
            spacing: 12

            Dots.Digits {
                width: parent.width
                ui: root.ui
                size: 22
                topPadding: 0
                bottomPadding: 0
                wrapMode: Text.Wrap
                text: root.asking?.title ?? ""
            }

            Dots.Words {
                width: parent.width
                ui: root.ui
                size: 14
                color: root.ui.dim
                wrapMode: Text.Wrap
                visible: text !== ""
                text: root.asking?.body ?? ""
            }

            // Ticked: a full dot, as in My apps
            Item {
                id: tick

                readonly property bool chosen: root.asking?.chosen === true

                visible: option.text !== ""
                width: parent.width
                height: Math.max(36, option.implicitHeight + 12)
                activeFocusOnTab: true
                Accessible.role: Accessible.CheckBox
                Accessible.name: option.text
                Accessible.checked: chosen
                Keys.onSpacePressed: root.ui.model.choose(!chosen)
                KeyNavigation.tab: no

                Rectangle {
                    id: ring

                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: 10
                    color: "transparent"
                    border.width: tick.activeFocus ? 2 : 1
                    border.color: tick.chosen || tick.activeFocus || press.containsMouse ? root.ui.text : root.ui.dim

                    Rectangle {
                        visible: tick.chosen
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        radius: 6
                        color: root.ui.text
                    }
                }

                Dots.Words {
                    id: option

                    anchors.verticalCenter: parent.verticalCenter
                    x: 32
                    width: parent.width - x
                    ui: root.ui
                    size: 14
                    wrapMode: Text.Wrap
                    text: root.asking?.option ?? ""
                }

                MouseArea {
                    id: press

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.ui.model.choose(!tick.chosen)
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24
            spacing: 8

            Parts.Key {
                id: no

                ui: root.ui
                text: root.ui.model.tr("Cancel")
                KeyNavigation.right: yes
                KeyNavigation.tab: yes
                onClicked: root.ui.model.answer(false)
            }

            Parts.Key {
                id: yes

                ui: root.ui
                current: true
                alarm: root.asking?.risky === true
                text: root.asking?.accept ?? ""
                KeyNavigation.left: no
                KeyNavigation.tab: tick.visible ? tick : no
                onClicked: root.ui.model.answer(true)
            }
        }
    }
}
