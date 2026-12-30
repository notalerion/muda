import QtQuick

// How much of something, in GB
Item {
    id: root

    property real from: 0
    property real to: 100
    property real value: 0
    signal moved(real value)

    width: parent.width
    height: 26

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        radius: 2
        color: "#33ffffff"

        Rectangle {
            width: knob.x + 9
            height: 4
            radius: 2
            color: "#e9e9ec"
        }
    }
    Rectangle {
        id: knob

        x: (root.width - width) * (root.value - root.from) / Math.max(1, root.to - root.from)
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        radius: 9
        color: "#ffffff"
    }
    MouseArea {
        function set(x: real): void {
            root.moved(Math.round((root.from + Math.max(0, Math.min(1, (x - 9) / (width - 18))) * (root.to - root.from)) / 10) * 10);
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: e => set(e.x)
        onPositionChanged: e => set(e.x)
    }
}
