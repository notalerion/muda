// SPDX-License-Identifier: GPL-3.0-or-later
// Every button of this face: a pill with an icon, words or both
import QtQuick

Rectangle {
    id: root

    property var look: null
    property string icon: ""
    property string text: ""
    property string says: text                  // for screen readers, where there are no words to see
    property bool filled: false                 // the main one
    property bool tonal: false
    property bool chosen: false
    property real iconFill: chosen || filled ? 1 : 0
    property color back: filled ? look.accentColor : chosen ? look.tone("secondaryContainer", "#384956", "#d3e5f5") : tonal ? look.control : Qt.alpha(look.text, 0)
    property color ink: filled ? look.accentInk : chosen ? look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : look.text
    signal clicked

    implicitHeight: 40
    implicitWidth: text ? words.implicitWidth + (icon ? 56 : 32) : implicitHeight
    radius: mouse.pressed ? 12 : height / 2
    color: Qt.tint(back, Qt.alpha(ink, !enabled ? 0 : mouse.pressed ? 0.14 : mouse.containsMouse ? 0.08 : 0))
    opacity: enabled ? 1 : 0.4
    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: says
    Accessible.onPressAction: root.clicked()
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return;
        event.accepted = true;
        root.clicked();
    }

    Behavior on radius {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: 120
        }
    }

    Symbol {
        id: symbol

        visible: root.icon !== ""
        x: root.text ? 14 : Math.round((root.width - width) / 2)
        anchors.verticalCenter: parent.verticalCenter
        size: root.implicitHeight < 36 ? 18 : 20
        fill: root.iconFill
        color: root.ink
        text: root.icon
    }

    Words {
        id: words

        x: root.icon ? 40 : 16
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width - x - 14)
        look: root.look
        strong: true
        color: root.ink
        text: root.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
