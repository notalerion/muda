// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/{cast,project,layouts,emoji}/nothing, which each had their own
// A tile to press in a panel that a key opens; higher than a button its words stand at the lower edge.
import QtQuick
import "glyph"

Rectangle {
    id: root

    property string label: ""
    property real px: 11
    property bool lit: false
    property color quiet: Theme.fg
    readonly property real wordsWidth: words.implicitWidth

    signal pressed

    implicitWidth: Math.max(132, root.wordsWidth + 32)
    implicitHeight: 44
    radius: 18
    color: root.lit ? (Theme.plain ? Theme.accent : Theme.fg) : area.containsMouse ? Theme.s3 : Theme.s2

    KeyText {
        id: words

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.height > 60 ? 16 : (root.height - height) / 2
        width: Math.min(implicitWidth, root.width - 16)
        elide: Text.ElideRight
        text: root.label
        color: root.lit ? Theme.bg : root.quiet
        px: root.px
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.pressed()
    }
}
