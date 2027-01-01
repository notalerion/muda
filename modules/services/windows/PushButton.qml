// SPDX-License-Identifier: GPL-3.0-or-later
// Buttons of Windows 11: `flat` for command bars, else with a border, `accent` for the first choice
import QtQuick
import "../kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string glyph: ""
    property string text: ""
    property string hint: ""
    property bool flat: false
    property bool accent: false
    property bool checked: false
    property int glyphSize: 16
    property bool bare: false              // only the glyph; the text is its name
    readonly property color ink: !enabled ? ui.off : accent ? ui.accentInk : ui.text
    signal clicked

    function use(): void {
        if (root.enabled)
            root.clicked();
    }

    implicitWidth: bare ? 36 : label.implicitWidth + (glyph ? 44 : 24)
    implicitHeight: 32
    radius: 4
    color: accent && enabled ? (mouse.pressed ? Qt.alpha(ui.accentColor, 0.8) : mouse.containsMouse ? Qt.alpha(ui.accentColor, 0.9) : ui.accentColor) : flat ? (!enabled ? "transparent" : mouse.pressed ? ui.pressed : mouse.containsMouse || checked ? ui.hover : "transparent") : !enabled ? ui.pressed : mouse.pressed ? ui.pressed : mouse.containsMouse ? ui.controlHover : ui.control
    border.width: flat || accent ? 0 : 1
    border.color: ui.controlStroke
    activeFocusOnTab: enabled

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: hint
    Accessible.checked: checked
    Accessible.onPressAction: use()
    Keys.onSpacePressed: event => event.isAutoRepeat || use()
    Keys.onReturnPressed: event => event.isAutoRepeat || use()
    Keys.onEnterPressed: event => event.isAutoRepeat || use()

    Behavior on color {
        ColorAnimation {
            duration: root.ui.time(83)
        }
    }

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.margins: -2
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: root.ui.text
    }

    Glyph {
        id: picture

        visible: root.glyph !== ""
        x: root.bare ? Math.round((parent.width - width) / 2) : 12
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        size: root.glyphSize
        name: root.glyph
        color: root.ink
    }

    Kit.Words {
        id: label

        visible: !root.bare
        x: root.glyph ? 34 : Math.max(6, Math.round((parent.width - implicitWidth) / 2))
        width: Math.min(implicitWidth, parent.width - (root.glyph ? 40 : 12))
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        size: root.flat ? 12 : 14
        color: root.ink
        text: root.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Kit.Hint {
        ui: root.ui
        text: root.hint || (root.bare ? root.text : "")
        shown: mouse.containsMouse && (root.bare || root.hint !== "")
        y: root.height + 6
    }
}
