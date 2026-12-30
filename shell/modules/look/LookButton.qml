// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property bool primary: false
    // Only words, no plate
    property bool plain: false
    readonly property color ink: root.primary ? Look.buttonFg : Look.fg

    signal clicked

    implicitWidth: Math.max(root.plain ? 0 : Look.windows ? 120 : 96, row.width + (Look.windows ? 24 : 36))
    implicitHeight: Look.buttonHeight
    radius: Look.buttonRadius
    opacity: root.enabled ? 1 : 0.4
    activeFocusOnTab: true
    color: root.primary ? (area.containsMouse ? Qt.tint(Look.button, Qt.alpha(Look.bg, 0.12)) : Look.button) : area.containsMouse ? Look.cardHover : root.plain ? "transparent" : Look.nothing ? "transparent" : Look.windows ? Look.field : Look.card
    border.width: root.activeFocus && !root.primary ? 2 : root.primary || root.plain ? 0 : 1
    border.color: root.activeFocus ? Look.fg : Look.fieldLine

    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: event => event.isAutoRepeat || root.clicked()
    Keys.onEnterPressed: event => event.isAutoRepeat || root.clicked()

    LookRing {
        visible: root.primary && root.activeFocus
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 8

        LookIcon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            color: root.ink
            size: 16
        }
        LookText {
            visible: root.text !== ""
            text: root.text
            color: root.ink
            font.family: Look.smallFont
            font.pixelSize: Look.nothing ? 12 : Look.text
            wrapMode: Text.NoWrap
        }
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: root.enabled
        cursorShape: Look.windows ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
