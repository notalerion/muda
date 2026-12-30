import QtQuick

// A small button. With a reason in `why` it is grey and says the reason instead
Rectangle {
    id: root

    property string text
    property string why
    // The one that most people want
    property bool strong
    readonly property bool asked: area.containsMouse || activeFocus
    signal clicked

    function press(): void {
        if (!root.why)
            root.clicked();
    }

    width: label.implicitWidth + 20
    height: 34
    radius: 8
    color: strong && !why ? (area.containsMouse ? "#ffffff" : "#dcdce0") : area.containsMouse && !root.why ? "#26ffffff" : "#14ffffff"
    border.color: "#1cffffff"
    activeFocusOnTab: visible
    Keys.onSpacePressed: root.press()
    Keys.onReturnPressed: e => e.isAutoRepeat || root.press()
    Keys.onEnterPressed: e => e.isAutoRepeat || root.press()
    Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
    Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()

    Words {
        id: label

        anchors.centerIn: parent
        text: root.text
        color: root.strong && !root.why ? "#161617" : "#f4f4f5"
        opacity: root.why ? .4 : 1
        font.pixelSize: 14
    }
    Ring {
        anchors.margins: 1
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.press()
    }
}
