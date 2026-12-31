// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    property alias text: name.text
    property alias note: note.text
    property bool on: false

    signal tapped

    width: parent?.width ?? 0
    height: 44
    radius: Theme.corner(22)
    color: root.on ? Theme.fg : Theme.surf("quick")

    Text {
        id: name

        anchors { left: parent.left; leftMargin: 18; right: note.left; rightMargin: note.text === "" ? 0 : 12; verticalCenter: parent.verticalCenter }
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
        color: root.on ? Theme.ink : Theme.fg
    }

    Lb {
        id: note

        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        px: 10
        color: root.on ? Theme.ink : Theme.grey
    }

    Tap {
        onTapped: root.tapped()
    }
}
