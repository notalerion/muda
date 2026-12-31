// SPDX-License-Identifier: GPL-3.0-or-later
// The button of a program: a pill with one word. While it works its dots light up one after the other, and a press cancels
pragma ComponentBehavior: Bound

import QtQuick
import ".." as Store
import "parts/parts" as Dots

Store.ProgramButton {
    id: root

    property var ui: null
    readonly property color ink: strong ? ui.base : ui.text
    readonly property bool stops: busy && hovered && !still

    store: ui.model
    implicitWidth: Math.max(big ? 148 : 78, busy ? row.width + 36 : words.implicitWidth + (big ? 48 : 30))
    implicitHeight: big ? 44 : 32
    radius: height / 2
    color: strong ? ui.text : hovered && !still ? ui.hover : "transparent"
    border.width: activeFocus ? 2 : strong || now.state === "installed" ? 0 : 1
    border.color: activeFocus ? ui.dim : ui.line

    Dots.Words {
        id: words

        visible: !root.busy || root.stops
        anchors.centerIn: parent
        ui: root.ui
        size: root.big ? 15 : 13
        color: root.now.state === "installed" ? root.ui.dim : root.ink
        text: root.busy ? root.ui.model.tr("Cancel") : root.now.text
    }

    Row {
        id: row

        visible: root.busy && !root.stops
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
}
