import QtQuick

// How much of something, in GB
Item {
    id: root

    property real from: 0
    property real to: 100
    property real value: 0
    property real step: 10
    signal moved(real value)

    width: parent.width
    height: 26
    activeFocusOnTab: visible
    Keys.onLeftPressed: root.moved(Math.max(root.from, root.value - root.step))
    Keys.onRightPressed: root.moved(Math.min(root.to, root.value + root.step))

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

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            visible: root.activeFocus && T.keys
            radius: 13
            color: "transparent"
            border.color: "#ffffff"
            border.width: 2
        }
    }
    MouseArea {
        function set(x: real): void {
            const part = Math.max(0, Math.min(1, (x - 9) / (width - 18)));
            root.moved(part === 1 ? root.to : Math.max(root.from, Math.min(root.to, Math.round((root.from + part * (root.to - root.from)) / root.step) * root.step)));
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: e => set(e.x)
        onPositionChanged: e => set(e.x)
    }
}
