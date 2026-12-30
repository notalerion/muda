// SPDX-License-Identifier: GPL-3.0-or-later
// The question before something important stops. Enter and Escape both mean no; yes has to be chosen.
import QtQuick
import "parts" as Parts

Rectangle {
    id: root

    property var ui: null
    readonly property var asking: ui.model.asking
    signal done

    visible: asking !== null
    color: ui.dark ? "#b3000000" : "#66000000"
    onAskingChanged: {
        if (asking)
            no.forceActiveFocus();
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

            Parts.Digits {
                width: parent.width
                ui: root.ui
                size: 22
                topPadding: 0
                bottomPadding: 0
                wrapMode: Text.Wrap
                text: root.asking?.title ?? ""
            }

            Parts.Words {
                width: parent.width
                ui: root.ui
                size: 14
                color: root.ui.dim
                wrapMode: Text.Wrap
                text: root.asking?.body ?? ""
            }
        }

        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24
            spacing: 8

            Key {
                id: no

                ui: root.ui
                text: root.ui.model.tr("Cancel")
                KeyNavigation.right: yes
                KeyNavigation.tab: yes
                onClicked: root.ui.model.answer(false)
            }

            Key {
                id: yes

                ui: root.ui
                alarm: true
                text: root.asking?.accept ?? ""
                KeyNavigation.left: no
                KeyNavigation.tab: no
                onClicked: root.ui.model.answer(true)
            }
        }
    }
}
