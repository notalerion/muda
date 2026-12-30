import QtQuick

// Words that do something
Words {
    id: root

    signal clicked

    activeFocusOnTab: visible
    font.underline: activeFocus && T.keys
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: e => e.isAutoRepeat || root.clicked()
    Keys.onEnterPressed: e => e.isAutoRepeat || root.clicked()

    MouseArea {
        anchors.fill: parent
        anchors.margins: -10
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
