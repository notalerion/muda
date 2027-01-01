// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.." as Style

// A text box with a magnifier
Rectangle {
    id: root

    property var page: null
    property string hint: ""
    property alias text: input.text

    width: Math.min(320, root.page?.width ?? 320)
    height: 32
    radius: 4
    clip: true
    color: root.page.kit.inputBg
    border.width: 1
    border.color: root.page.kit.inputBorder

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: input.activeFocus ? 2 : 1
        color: input.activeFocus ? root.page.kit.accent : root.page.kit.inputBottomBorder
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 36
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        activeFocusOnTab: true
        selectByMouse: true
        color: root.page.kit.fg
        selectionColor: root.page.kit.accent
        selectedTextColor: root.page.kit.accentFg
        font.family: root.page.kit.fontFamily
        font.pixelSize: Style.Looks.text(14)

        Label {
            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            soft: true
            visible: input.text === ""
            text: root.hint
        }

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }

    SettingsIcon {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        size: 16
        color: root.page.kit.subfg
    }
}
