// SPDX-License-Identifier: GPL-3.0-or-later
// A row of the pane at the left: a page or a kind
import QtQuick

Rectangle {
    id: root

    property var look: null
    property string icon: ""
    property string text: ""
    property string count: ""
    property bool chosen: false
    property bool first: false
    property bool last: false
    readonly property color ink: chosen ? look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : look.text
    signal clicked

    width: parent?.width ?? 0
    height: 48
    topLeftRadius: chosen ? 24 : first ? 20 : 4
    topRightRadius: topLeftRadius
    bottomLeftRadius: chosen ? 24 : last ? 20 : 4
    bottomRightRadius: bottomLeftRadius
    color: Qt.tint(chosen ? look.tone("secondaryContainer", "#384956", "#d3e5f5") : look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(ink, mouse.containsMouse ? 0.08 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${text}, ${count}`
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Symbol {
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        fill: root.chosen ? 1 : 0
        color: root.chosen ? root.ink : root.look.dim
        text: root.icon
    }

    Words {
        x: 50
        width: number.x - x - 8
        anchors.verticalCenter: parent.verticalCenter
        look: root.look
        strong: root.chosen
        color: root.ink
        text: root.text
    }

    Words {
        id: number

        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        look: root.look
        color: root.chosen ? root.ink : root.look.dim
        font.pixelSize: 13
        text: root.count
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
