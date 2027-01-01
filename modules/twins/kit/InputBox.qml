// SPDX-License-Identifier: GPL-3.0-or-later
// A field for one line of text, with the accent under it while it is written in
// New: properties.qml, system.qml, notepad/Finder.qml and calculator/Dates.qml each had it
import QtQuick

TextBox {
    id: root

    property string value: ""
    property string hint: ""
    property int pad: 8
    property bool wrong: false
    property color restLine: "transparent"

    function take(): void {
        root.focusInput();
    }

    onValueChanged: if (root.text !== value) root.text = value

    placeholder: hint
    leftPad: pad
    emptiesByEscape: false
    implicitWidth: 200
    radius: 4
    color: ui.control
    border.color: wrong ? ui.look.shade("bad", "#c42b1c", "#c42b1c") : ui.stroke

    Rectangle {
        readonly property bool written: root.input.activeFocus && !root.input.readOnly

        anchors.bottom: parent.bottom
        x: Math.floor(root.radius / 2)
        width: parent.width - 2 * x
        height: written ? 2 : 1
        color: written ? root.ui.accentColor : root.restLine
    }
}
