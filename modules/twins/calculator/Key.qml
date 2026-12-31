// SPDX-License-Identifier: GPL-3.0-or-later
// One key: numbers lighter than the rest, = in the accent
import QtQuick
import "../kit"

Rectangle {
    id: root

    property var ui: null
    property string text: ""
    property string icon: ""
    property string sup: ""         // small, above on the right
    property string before: ""      // small, above on the left
    property int size: 16
    property bool serif: false      // Windows sets x in italics
    property bool number: false
    property bool main: false
    property bool flat: false
    property bool checked: false
    property bool lit: false        // pressed on the keyboard
    readonly property bool blue: main || checked
    readonly property color ink: !enabled ? ui.off : blue ? ui.accentInk : ui.text
    signal clicked

    // Without the Windows font the signs are plain letters
    readonly property string sign: Glyphs.family ? "" : ({ "divide": "÷", "multiply": "×", "subtract": "−", "plus": "+", "equals": "=" })[icon] ?? ""

    radius: 4
    color: {
        const h = mouse.containsMouse, p = mouse.pressed || lit;
        if (root.blue)
            return root.ui.accentColor;
        if (root.flat)
            return p && enabled ? root.ui.pressed : h && enabled ? root.ui.hover : "transparent";
        const [night, day] = p ? [root.number ? "#323232" : "#282828", "#f5f5f5"]
            : h ? (root.number ? ["#323232", "#f9f9f9"] : ["#3b3b3b", "#f3f3f3"])
            : root.number ? ["#3b3b3b", "#ffffff"] : ["#323232", "#f9f9f9"];
        return root.ui.look.shade("control", night, day);
    }
    readonly property real pressure: root.blue ? (mouse.pressed || lit ? 0.8 : mouse.containsMouse ? 0.9 : 1) : 1
    opacity: root.pressure
    border.width: flat || blue ? 0 : 1
    border.color: ui.look.shade("stroke", "#0fffffff", "#e8e8e8")

    Rectangle {     // the lower edge is darker
        visible: !root.flat && !root.blue && !root.ui.dark
        anchors.bottom: parent.bottom
        x: 2
        width: parent.width - 4
        height: 1
        color: root.ui.look.shade("stroke", "#d2d2d2", "#d2d2d2")
    }

    Row {
        anchors.centerIn: parent
        visible: root.icon === "" || root.sign !== ""

        Words {
            visible: text !== ""
            ui: root.ui
            size: Math.round(root.size * 0.65)
            color: root.ink
            text: root.before
        }

        Words {
            ui: root.ui
            size: root.sign ? 20 : root.size
            font.family: root.serif ? "Noto Serif" : ui.font
            font.italic: root.serif
            color: root.ink
            text: root.sign || root.text
        }

        Words {
            visible: text !== ""
            ui: root.ui
            size: Math.round(root.size * 0.65)
            color: root.ink
            text: root.sup
        }
    }

    Icon {
        anchors.centerIn: parent
        visible: root.icon !== "" && root.sign === ""
        size: 16
        name: root.sign === "" ? root.icon : ""
        color: root.ink
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
