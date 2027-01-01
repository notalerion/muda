// SPDX-License-Identifier: GPL-3.0-or-later
// The button of a program: Install, Open, Update; while something is done with it, its progress, and a press cancels
import QtQuick
import ".." as Store
import "kit" as Kit
import "parts" as Parts

Store.ProgramButton {
    id: root

    property var ui: null
    readonly property bool quiet: now.state === "installed"
    readonly property bool blue: !busy && (big && !quiet || now.state === "update")
    readonly property color ink: blue ? ui.accentInk : quiet ? ui.dim : ui.text

    store: ui.model
    implicitWidth: Math.max(big ? 120 : 72, words.implicitWidth + 24)
    implicitHeight: big ? 36 : 28
    radius: 4
    color: blue ? (pressed ? Qt.alpha(ui.accentColor, 0.8) : hovered ? Qt.alpha(ui.accentColor, 0.9) : ui.accentColor) : quiet ? "transparent" : pressed ? ui.pressed : hovered ? ui.controlHover : ui.control
    border.width: blue || quiet ? 0 : 1
    border.color: ui.controlStroke

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.margins: -3
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: root.ui.text
    }

    Kit.Words {
        id: words

        readonly property string percent: `${Math.round(root.now.progress * 100)}%`

        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 12)
        ui: root.ui
        size: root.big ? 14 : 12
        strong: root.blue
        color: root.ink
        text: root.busy && root.hovered && !root.still ? root.store.tr("Cancel") : root.busy && !root.big && root.now.progress >= 0 ? percent : root.now.text
    }

    // Progress along the lower edge
    Parts.Runner {
        visible: root.busy
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        ui: root.ui
        value: root.now.progress
    }
}
