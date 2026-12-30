// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Act (GPL-3.0)
import QtQuick
import ".."
import "../.."

Rectangle {
    id: root

    property var kit: null
    property string text: ""
    property bool bad: false
    property bool on: false

    readonly property bool over: root.enabled && area.containsMouse
    readonly property bool filled: root.on || (root.bad && root.over)
    readonly property color strong: (root.bad ? root.kit?.danger : root.kit?.fg) ?? "#f2f2f2"

    signal clicked

    width: label.implicitWidth + 40
    height: 44
    radius: 22
    opacity: root.enabled ? 1 : 0.42
    color: (root.filled ? root.strong : area.pressed ? root.kit?.quiet : root.over ? root.kit?.trackBg : root.kit?.tile) ?? "#1a1a1a"

    GlyphLabel {
        id: label

        anchors.centerIn: parent
        text: root.text
        color: root.filled ? (root.bad ? "#ffffff" : root.kit?.ink ?? "#000000") : root.strong
    }
    Tap {
        id: area

        anchors.fill: parent
        hoverEnabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
