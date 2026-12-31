// SPDX-License-Identifier: GPL-3.0-or-later
// "Type of file:   Text Document (.txt)": the value can be selected and copied, as in Windows
import QtQuick
import "../kit"

Item {
    id: root

    property var ui: null
    property string name: ""
    property string value: ""
    property int at: 82

    width: parent?.width ?? 0
    height: 26
    visible: value !== ""

    Words {
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        text: root.name
    }

    TextInput {
        id: field

        x: root.at
        width: parent.width - root.at
        anchors.verticalCenter: parent.verticalCenter
        readOnly: true
        selectByMouse: true
        clip: true
        visible: activeFocus || !short.cut
        text: root.value
        color: root.ui.text
        selectionColor: root.ui.accentColor
        selectedTextColor: root.ui.accentInk
        font.family: root.ui.font
        font.pixelSize: 12
        renderType: Text.NativeRendering
        onActiveFocusChanged: if (!activeFocus) cursorPosition = 0

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }

    TextMetrics {
        id: short

        text: root.value
        font: field.font
        elide: Text.ElideMiddle
        elideWidth: field.width
        // The elided text decides which of the two is seen
        readonly property bool cut: elidedText !== root.value
    }

    Words {
        x: root.at
        width: field.width
        anchors.verticalCenter: parent.verticalCenter
        visible: !field.visible
        ui: root.ui
        elide: Text.ElideMiddle
        text: root.value
    }

    MouseArea {
        id: mouse

        x: root.at
        width: field.width
        height: parent.height
        enabled: !field.visible
        hoverEnabled: true
        onClicked: {
            field.forceActiveFocus();
            field.selectAll();
        }
    }

    Hint {
        ui: root.ui
        text: root.value
        shown: mouse.enabled && mouse.containsMouse
    }
}
