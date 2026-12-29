import QtQuick

Rectangle {
    property color bgColor: "#181926"
    property color borderColor: "#363a4f"
    property int cornerRadius: 14

    color: bgColor
    radius: cornerRadius
    border {
        width: 1
        color: borderColor
    }
}
