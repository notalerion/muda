// SPDX-License-Identifier: GPL-3.0-or-later
// One number of the summary; pressing it shows what it counts
import QtQuick

Rectangle {
    id: root

    property var look: null
    property string icon: ""
    property int count: 0
    property string text: ""
    property bool chosen: false
    property bool alarm: false
    readonly property color ink: alarm ? look.tone("onErrorContainer", "#ffdad6", "#410002") : chosen ? look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : look.text
    readonly property bool slim: width < 150
    signal clicked

    height: 72
    radius: mouse.pressed ? 16 : 24
    color: Qt.tint(alarm ? look.tone("errorContainer", "#93000a", "#ffdad6") : chosen ? look.tone("secondaryContainer", "#384956", "#d3e5f5") : look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(ink, mouse.containsMouse ? 0.08 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${count} ${text}`
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Behavior on radius {
        NumberAnimation {
            duration: 150
        }
    }

    Symbol {
        visible: !root.slim
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        size: 26
        fill: root.chosen || root.alarm ? 1 : 0
        color: root.ink
        text: root.icon
    }

    Column {
        x: root.slim ? 16 : 58
        width: parent.width - x - 10
        anchors.verticalCenter: parent.verticalCenter

        Words {
            width: parent.width
            look: root.look
            color: root.ink
            font.pixelSize: 24
            text: root.count
        }

        Words {
            width: parent.width
            look: root.look
            color: root.ink
            opacity: 0.8
            font.pixelSize: 12
            text: root.text
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
