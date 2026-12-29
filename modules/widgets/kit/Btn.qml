// SPDX-License-Identifier: GPL-3.0-or-later
// A button: words, a picture or both. `main` for the one that matters, `flat` for none of its own ground
import QtQuick

Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property bool main: false
    property bool flat: root.text === ""
    property bool on: false
    property int iconSize: 16
    property string hint: ""
    readonly property alias hovered: area.containsMouse
    property color ink: root.main || root.on ? Kit.look.accentInk : Kit.look.fg

    signal clicked()

    implicitWidth: root.text === "" ? 28 : row.implicitWidth + 24
    implicitHeight: 28
    radius: Math.min(height / 2, Kit.look.buttonRadius)
    opacity: root.enabled ? 1 : 0.4
    color: root.main || root.on ? Qt.lighter(Kit.look.accent, area.pressed ? 0.85 : area.containsMouse ? 1.1 : 1) : area.pressed ? Kit.look.line : area.containsMouse ? Kit.look.hover : root.flat ? "transparent" : Kit.look.tile
    border.width: Kit.look.windows && !root.flat && !root.main && !root.on ? 1 : 0
    border.color: Kit.look.line
    Accessible.role: Accessible.Button
    Accessible.name: root.text || root.hint

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            name: root.icon
            size: root.iconSize
            color: root.ink
        }

        Txt {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.text !== ""
            text: root.text
            color: root.ink
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
