// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml (the row `chips`)
import QtQuick

Rectangle {
    id: root

    property string text: ""
    property bool on: false
    signal tapped

    width: words.width + 32
    height: words.height + 20
    radius: height / 2
    color: root.on ? Theme.fg : "transparent"

    Lb {
        id: words

        anchors.centerIn: parent
        text: root.text
        px: 11
        color: root.on ? Theme.ink : Theme.grey
    }

    Tap {
        activeFocusOnTab: false
        onTapped: root.tapped()
    }
}
