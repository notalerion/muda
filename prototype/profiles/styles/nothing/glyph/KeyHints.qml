// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its line of keys on a plate (GPL-3.0)
import QtQuick

Item {
    id: root

    property var words: []
    property bool plated: false

    implicitWidth: row.width
    implicitHeight: row.height

    Rectangle {
        anchors { fill: parent; leftMargin: -26; rightMargin: -26; topMargin: -12; bottomMargin: -12 }
        visible: root.plated
        radius: height / 2
        color: Theme.surf("panels")
        border { width: 1; color: Theme.rim("panels") }
    }

    Row {
        id: row

        spacing: 34

        Repeater {
            model: root.words

            Lb {
                required property string modelData

                text: modelData
            }
        }
    }
}
