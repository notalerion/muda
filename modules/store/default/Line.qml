// SPDX-License-Identifier: GPL-3.0-or-later
// A joined row of the library, the downloads and my apps. What stands at the right comes from the list.
import QtQuick
import "parts" as Parts

Rectangle {
    id: root

    property var model: null
    property var look: null
    property string icon: ""
    property string title: ""
    property string under: ""
    property bool wrong: false
    property real part: 0               // of a download, 0 to 1
    property bool first: false
    property bool last: false
    property bool press: true
    default property alias end: end.data
    signal clicked

    height: 72
    topLeftRadius: first ? 24 : 4
    topRightRadius: topLeftRadius
    bottomLeftRadius: last ? 24 : 4
    bottomRightRadius: bottomLeftRadius
    color: Qt.tint(look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(look.text, press && mouse.containsMouse ? 0.06 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: press
    Accessible.role: Accessible.ListItem
    Accessible.name: `${title}. ${under}`
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: root.press
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Rectangle {
        visible: root.part > 0
        x: 76
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        width: (parent.width - x - 20) * root.part
        height: 4
        radius: 2
        color: root.look.accentColor
    }

    Picture {
        x: 16
        y: 14
        width: 44
        height: 44
        look: root.look
        source: root.icon
        letter: root.title
    }

    Column {
        x: 76
        anchors.verticalCenter: parent.verticalCenter
        width: end.x - x - 12
        spacing: 2

        Parts.Words {
            width: parent.width
            look: root.look
            strong: true
            font.pixelSize: 15
            text: root.title
        }

        Parts.Words {
            width: parent.width
            visible: text !== ""
            look: root.look
            color: root.wrong ? root.look.bad : root.look.dim
            font.pixelSize: 13
            text: root.under
        }
    }

    Row {
        id: end

        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
    }
}
