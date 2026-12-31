// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Rectangle {
    id: wide

    property alias text: wideText.text
    property bool live: false

    signal tapped

    width: parent?.width ?? 0
    height: 44
    radius: Theme.corner(22)
    color: Theme.fg

    Row {
        anchors.centerIn: parent
        spacing: 10

        Rectangle {
            visible: wide.live
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 10
            radius: 5
            color: Theme.accent
        }

        Lb {
            id: wideText

            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, wide.width - 24)
            elide: Text.ElideRight
            px: 11
            color: Theme.ink
        }
    }

    Tap {
        onTapped: wide.tapped()
    }
}
