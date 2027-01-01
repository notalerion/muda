import QtQuick
import qs.components

TextButtonBase {
    id: root

    property alias text: label.text
    readonly property alias label: label

    implicitWidth: label.implicitWidth + horizontalPadding * 2
    implicitHeight: label.implicitHeight + verticalPadding * 2

    StyledText {
        id: label

        anchors.centerIn: parent
        color: root.onColour
        font: root.font
    }
}
