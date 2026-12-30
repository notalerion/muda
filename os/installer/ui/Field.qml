import QtQuick

Column {
    id: root

    property string label
    property alias value: input.text
    property bool secret

    width: parent.width
    spacing: 7

    Words {
        text: root.label
        color: "#a5a5aa"
        font.pixelSize: 14
    }
    Rectangle {
        width: parent.width
        height: 46
        radius: 8
        color: "#0dffffff"
        border.color: input.activeFocus ? "#d9ffffff" : "#26ffffff"

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            verticalAlignment: TextInput.AlignVCenter
            color: "#f4f4f5"
            font.family: "Inter Variable"
            font.pixelSize: 16
            echoMode: root.secret ? TextInput.Password : TextInput.Normal
            clip: true
        }
    }
}
