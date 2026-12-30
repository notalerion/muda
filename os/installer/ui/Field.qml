import QtQuick

Column {
    id: root

    property string label
    // At the right of the label, such as the keyboard it is typed with
    property string hint
    property alias value: input.text
    property alias input: input
    property bool secret
    property bool shown
    signal typed(string text)

    width: parent.width
    spacing: 7

    Item {
        width: parent.width
        height: name.height

        Words {
            id: name

            text: root.label
            color: "#a5a5aa"
            font.pixelSize: 14
        }
        Words {
            anchors.right: parent.right
            text: root.hint
            color: "#8f8f94"
            font.pixelSize: 13
        }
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
            anchors.rightMargin: root.secret ? eye.width + 28 : 14
            verticalAlignment: TextInput.AlignVCenter
            color: "#f4f4f5"
            font.family: "Inter Variable"
            font.pixelSize: 16
            echoMode: root.secret && !root.shown ? TextInput.Password : TextInput.Normal
            clip: true
            selectByMouse: true
            activeFocusOnTab: true
            onTextEdited: root.typed(text)
        }
        Words {
            id: eye

            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.secret
            text: T.tr(root.shown ? "Hide" : "Show")
            color: "#c4c4c8"
            font.pixelSize: 13

            MouseArea {
                anchors.fill: parent
                anchors.margins: -12
                onClicked: root.shown = !root.shown
            }
        }
    }
}
