// SPDX-License-Identifier: GPL-3.0-or-later
// The button of a program: a pill with one word. While it works its dots light up one after the other, and a press cancels
pragma ComponentBehavior: Bound

import QtQuick
import "parts/parts" as Dots

Rectangle {
    id: root

    property var ui: null
    property string ident: ""
    property bool big: false
    readonly property var what: ui.model.actionOf(ident)
    readonly property string state_: what?.state ?? ""
    readonly property bool busy: ["waiting", "working", "removing"].includes(state_)
    readonly property real part: busy ? what.progress ?? -1 : 0
    readonly property bool strong: state_ === "update" || big && state_ === "get"
    readonly property color ink: strong ? ui.base : ui.text

    readonly property bool still: state_ === "installed" || busy && !what.cancel

    function use(): void {
        if (root.still)
            return;
        if (root.busy)
            root.ui.model.cancel(root.ident);
        else
            root.ui.model.act(root.ident);
    }

    implicitWidth: Math.max(big ? 148 : 78, busy ? row.width + 36 : words.implicitWidth + (big ? 48 : 30))
    implicitHeight: big ? 44 : 32
    radius: height / 2
    color: strong ? ui.text : mouse.containsMouse && !still ? ui.hover : "transparent"
    border.width: activeFocus ? 2 : strong || state_ === "installed" ? 0 : 1
    border.color: activeFocus ? ui.dim : ui.line
    activeFocusOnTab: !still
    Accessible.role: Accessible.Button
    Accessible.name: `${what?.text ?? ""}, ${ui.model.appById[ident]?.name ?? ""}`
    Accessible.onPressAction: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()
    Keys.onSpacePressed: use()

    Dots.Words {
        id: words

        visible: !root.busy || mouse.containsMouse && !root.still
        anchors.centerIn: parent
        ui: root.ui
        size: root.big ? 15 : 13
        color: root.state_ === "installed" ? root.ui.dim : root.ink
        text: root.busy ? root.ui.model.tr("Cancel") : root.what?.text ?? ""
    }

    Row {
        id: row

        visible: root.busy && !(mouse.containsMouse && !root.still)
        anchors.centerIn: parent
        spacing: 3

        Repeater {
            model: 10

            Rectangle {
                id: dot

                required property int index

                width: root.big ? 7 : 5
                height: width
                radius: width / 2
                color: root.part >= 0 && index < Math.max(1, Math.round(root.part * 10)) ? root.ui.text : root.ui.dotOff

                // No number known: a light runs through
                SequentialAnimation on opacity {
                    running: root.busy && root.part < 0 && root.visible
                    loops: Animation.Infinite
                    alwaysRunToEnd: true

                    PauseAnimation {
                        duration: dot.index * 90
                    }
                    NumberAnimation {
                        to: 0.2
                        duration: 250
                    }
                    NumberAnimation {
                        to: 1
                        duration: 250
                    }
                    PauseAnimation {
                        duration: (10 - dot.index) * 90
                    }
                }
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.use()
    }
}
