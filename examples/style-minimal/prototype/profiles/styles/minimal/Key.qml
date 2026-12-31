import QtQuick

Rectangle {
    id: root

    required property var tokens
    property string text: ""
    property bool chosen: false

    signal pressed

    implicitWidth: label.implicitWidth + 24
    implicitHeight: 28
    radius: height / 2
    color: root.chosen ? root.tokens.accent : area.pressed ? root.tokens.border : area.containsMouse ? root.tokens.raised : "transparent"

    Text {
        id: label

        anchors.centerIn: parent
        text: root.text
        textFormat: Text.PlainText
        color: root.chosen ? root.tokens.bg : root.tokens.fg
        font.family: root.tokens.fontFamily
        font.pixelSize: 14
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.pressed()
    }
}
