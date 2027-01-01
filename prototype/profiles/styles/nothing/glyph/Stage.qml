// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Stage.qml
// The drawing of 1920 x 1080 over its parent: inside, everything is measured as in the original
import QtQuick
import Quickshell

Item {
    property var screen: null
    property bool grows: false
    readonly property real s: grows ? Theme.largerOn(screen ?? Quickshell.screens[0]) : screen ? Theme.scaleOf(screen) : Theme.s

    width: parent.width / s
    height: parent.height / s
    scale: s
    transformOrigin: Item.TopLeft
}
