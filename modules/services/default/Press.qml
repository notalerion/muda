// SPDX-License-Identifier: GPL-3.0-or-later
// Every button of this face: a pill with an icon, words or both
import QtQuick

Pressable {
    id: root

    property string icon: ""
    property string text: ""
    property bool filled: false                 // the main one
    property bool tonal: false
    property bool chosen: false
    property real iconFill: chosen || filled ? 1 : 0
    property color back: filled && !enabled ? Qt.alpha(look.text, 0.3) : filled ? look.accentColor : chosen ? look.tone("secondaryContainer", "#384956", "#d3e5f5") : tonal ? look.control : Qt.alpha(look.text, 0)
    property color ink: filled && enabled ? look.accentInk : chosen ? look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : look.text

    implicitHeight: 40
    implicitWidth: text ? words.implicitWidth + (icon ? 56 : 32) : implicitHeight
    radius: pressed ? 12 : height / 2
    color: Qt.tint(back, Qt.alpha(ink, !enabled ? 0 : pressed ? 0.14 : hovered ? 0.08 : 0))
    opacity: enabled ? 1 : 0.4
    says: text

    Behavior on radius {
        NumberAnimation {
            duration: root.look.time(150)
            easing.type: Easing.OutCubic
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: root.look.time(120)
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
}
