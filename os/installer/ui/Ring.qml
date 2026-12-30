import QtQuick

// Where the keyboard is
Rectangle {
    anchors.fill: parent
    anchors.margins: 3
    visible: parent.activeFocus && T.keys
    radius: Math.max(0, parent.radius - 3)
    color: "transparent"
    border.color: "#ffffff"
    border.width: 2
}
