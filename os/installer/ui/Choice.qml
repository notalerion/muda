import QtQuick

// One answer out of several: a card with a title, a line below and a tick.
Rectangle {
    id: root

    property string title
    property string text
    property bool chosen
    property string mark: "✓"
    property bool off
    default property alias extra: more.data
    signal picked

    width: parent.width
    implicitHeight: Math.max(60, body.implicitHeight + 28)
    radius: 10
    color: chosen ? "#1fffffff" : area.containsMouse && !off ? "#12ffffff" : "#0affffff"
    border.color: chosen ? "#d9ffffff" : "#1cffffff"
    border.width: chosen ? 1.5 : 1
    opacity: off ? .45 : 1

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.off
        onClicked: root.picked()
    }
    Column {
        id: body

        x: 18
        width: parent.width - 36 - (tick.visible ? 40 : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Words {
            text: root.title
            font.pixelSize: 16
            font.weight: Font.Medium
        }
        Words {
            visible: root.text !== ""
            width: parent.width
            text: root.text
            color: "#a5a5aa"
            font.pixelSize: 14
        }
        Item {
            id: more

            visible: children.length > 0
            width: parent.width
            height: childrenRect.y + childrenRect.height + 4
        }
    }
    Words {
        id: tick

        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        visible: root.chosen
        text: root.mark
        font.pixelSize: 18
    }
}
