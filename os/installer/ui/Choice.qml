import QtQuick

// One answer out of several: a card with a title, a line below and a tick.
Rectangle {
    id: root

    property string title
    property string text
    property bool chosen
    property string mark: "✓"
    property bool off
    // Says something, is not an answer
    property bool fixed
    // One of several that can be chosen together
    property bool many
    readonly property bool open: !off && !fixed
    default property alias extra: more.data
    signal picked

    function press(event: var): void {
        // Enter on what is chosen already goes on to the next page
        event.accepted = !event.isAutoRepeat && (root.many || !root.chosen);
        if (event.accepted)
            root.picked();
    }

    activeFocusOnTab: open
    Keys.onSpacePressed: root.picked()
    Keys.onReturnPressed: e => root.press(e)
    Keys.onEnterPressed: e => root.press(e)

    width: parent.width
    implicitHeight: Math.max(60, body.implicitHeight + 28)
    radius: 10
    color: chosen ? "#1fffffff" : area.containsMouse && open ? "#12ffffff" : "#0affffff"
    border.color: chosen ? "#d9ffffff" : "#1cffffff"
    border.width: chosen ? 1.5 : 1

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        enabled: root.open
        onClicked: root.picked()
    }
    Ring {}
    Column {
        id: body

        x: 18
        width: parent.width - 36 - (root.chosen || root.open ? 40 : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Words {
            text: root.title
            opacity: root.off ? .45 : 1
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
            // Of what is to be seen
            height: {
                let end = 0;
                for (const child of children)
                    if (child.visible)
                        end = Math.max(end, child.y + child.height + 4);
                return end;
            }
        }
    }
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        visible: root.open && !root.chosen
        width: 18
        height: 18
        radius: root.many ? 5 : 9
        color: "transparent"
        border.color: "#8f8f94"
        border.width: 1.5
    }
    Words {

        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        visible: root.chosen
        text: root.mark
        font.pixelSize: 18
    }
}
