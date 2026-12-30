// SPDX-License-Identifier: GPL-3.0-or-later
// The button of a program: Install, Open, Update; while something is done with it, its progress, and a press cancels
import QtQuick
import "kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string app: ""
    property bool large: false              // the one of the page: wide, with all words
    readonly property var model: ui.model
    readonly property var now: model.actionOf(app)
    readonly property bool busy: ["waiting", "working", "removing"].includes(now.state)
    readonly property bool quiet: now.state === "installed"
    readonly property bool blue: !busy && (large && !quiet || now.state === "update")
    readonly property bool usable: !quiet && (!busy || now.cancel)
    readonly property color ink: blue ? ui.accentInk : quiet ? ui.dim : ui.text

    function use(): void {
        if (!root.usable)
            return;
        if (root.busy)
            root.model.cancel(root.app);
        else
            root.model.act(root.app);
    }

    implicitWidth: Math.max(large ? 120 : 72, words.implicitWidth + 24)
    implicitHeight: large ? 36 : 28
    radius: 4
    color: blue ? (mouse.pressed ? Qt.alpha(ui.accentColor, 0.8) : mouse.containsMouse ? Qt.alpha(ui.accentColor, 0.9) : ui.accentColor) : quiet ? "transparent" : mouse.pressed ? ui.pressed : mouse.containsMouse ? ui.controlHover : ui.control
    border.width: blue || quiet ? 0 : 1
    border.color: ui.controlStroke
    activeFocusOnTab: usable || activeFocus
    Accessible.role: Accessible.Button
    Accessible.name: `${now.text}, ${model.appById[app]?.name ?? ""}`
    Accessible.onPressAction: use()
    Keys.onSpacePressed: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()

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
        size: root.large ? 14 : 12
        strong: root.blue
        color: root.ink
        text: root.busy && mouse.containsMouse && root.now.cancel ? root.model.tr("Cancel") : root.busy && !root.large && root.now.progress >= 0 ? percent : root.now.text
    }

    // Progress along the lower edge
    Bar {
        visible: root.busy
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        ui: root.ui
        value: root.now.progress
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.use()
    }
}
