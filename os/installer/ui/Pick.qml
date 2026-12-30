import QtQuick

// A few short answers side by side
Rectangle {
    id: root

    property var options: []
    property int at: 0
    signal picked(int index)

    width: row.width + 6
    height: 32
    radius: 8
    color: "#33000000"
    activeFocusOnTab: true
    Keys.onLeftPressed: if (root.at > 0) root.picked(root.at - 1)
    Keys.onRightPressed: if (root.at < root.options.length - 1) root.picked(root.at + 1)

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        visible: root.activeFocus && T.keys
        radius: 11
        color: "transparent"
        border.color: "#ffffff"
        border.width: 2
    }
    Row {
        id: row

        x: 3
        y: 3

        Repeater {
            model: root.options

            Rectangle {
                id: one

                required property int index
                required property string modelData

                width: label.implicitWidth + 26
                height: 26
                radius: 6
                color: index === root.at ? "#e9e9ec" : "transparent"

                Words {
                    id: label

                    anchors.centerIn: parent
                    text: one.modelData
                    color: one.index === root.at ? "#141415" : "#b9b9bc"
                    font.pixelSize: 13
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.picked(one.index)
                }
            }
        }
    }
}
