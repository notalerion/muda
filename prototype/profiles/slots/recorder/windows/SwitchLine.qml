// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    required property var choice

    width: parent.width
    visible: root.choice.there
    enabled: root.choice.can
    spacing: 12
    opacity: root.enabled ? 1 : 0.5

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        WText {
            Layout.fillWidth: true
            text: root.choice.text
            wrapMode: Text.WordWrap
            font.pixelSize: Looks.text(14)
        }
        WText {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.choice.sub
            wrapMode: Text.WordWrap
            color: Looks.colors.subfg
        }
    }

    WSwitch {
        id: knob

        checked: root.choice.on
        onClicked: {
            root.choice.press();
            knob.checked = Qt.binding(() => root.choice.on);
        }
    }
}
