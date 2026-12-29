// SPDX-License-Identifier: GPL-3.0-or-later
// A picture of the panels a key opens: dots, or Caelestia's icon font. A round button when pressed is used
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property var tokens
    required property var theme
    property string name: ""
    property string text: "" // instead of a picture
    property string symbol: root.name // its name in Material Symbols
    property real size: 18
    property bool lit: false
    property bool button: true

    signal pressed

    width: root.button ? 36 : root.size
    height: root.width

    Rectangle {
        anchors.fill: parent
        visible: root.button
        radius: width / 2
        color: root.lit ? (root.tokens?.plain ? root.theme.accent : root.theme.fg) : area.containsMouse ? root.theme.s3 : "transparent"
    }

    Loader {
        id: picture

        readonly property color colour: root.lit ? root.theme.bg : area.containsMouse ? root.theme.fg : root.theme.grey

        anchors.centerIn: parent
        active: root.text === ""
        sourceComponent: root.tokens?.plain ? symbolPicture : dots
    }

    KeyText {
        anchors.centerIn: parent
        visible: root.text !== ""
        tokens: root.tokens
        text: root.text
        color: picture.colour
        px: 18
        font.letterSpacing: 0
    }

    Component {
        id: dots

        DotIcon {
            name: root.name
            size: root.size
            color: picture.colour
        }
    }

    Component {
        id: symbolPicture

        Text {
            text: root.symbol
            color: picture.colour
            font.family: "Material Symbols Rounded"
            font.pixelSize: root.size + 2
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.button
        hoverEnabled: true
        onClicked: root.pressed()
    }
}
