// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Pick.qml, its pills (GPL-3.0)
import QtQuick
import qs.pieces

ScreenWays {
    id: root

    property var control: null
    property var tokens: ({})

    value: String(root.control?.value ?? "separate")
    ground: root.kit.tile
    groundHovered: root.kit.trackBg
    groundPressed: root.kit.quiet
    groundChosen: root.kit.fg
    chosenFg: root.kit.ink
    chosenSubfg: root.kit.quiet
    outlined: false
    corner: 32
    room: 24
    onPicked: value => root.control.picked(value)
}
