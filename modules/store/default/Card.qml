// SPDX-License-Identifier: GPL-3.0-or-later
// One program in a row or a grid: a press opens its page
import QtQuick
import "parts" as Parts

Rectangle {
    id: root

    property var model: null
    property var look: null
    property string ident: ""
    readonly property var app: model.appById[ident] ?? null

    function use(): void {
        root.model.visit("app", root.ident);
    }

    implicitWidth: 280
    implicitHeight: 128
    radius: mouse.pressed ? 16 : 24
    color: Qt.tint(look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(look.text, mouse.containsMouse ? 0.06 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${app?.name ?? ""}. ${app?.summary ?? ""}`
    Accessible.onPressAction: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()
    Keys.onSpacePressed: use()

    Behavior on radius {
        NumberAnimation {
            duration: 150
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.use()
    }

    Picture {
        x: 16
        y: 16
        width: 56
        height: 56
        look: root.look
        source: root.app?.icon ?? ""
        letter: root.app?.name ?? ""
    }

    Column {
        x: 86
        y: 14
        width: parent.width - x - 16
        spacing: 2

        Parts.Words {
            width: parent.width
            look: root.look
            strong: true
            font.pixelSize: 16
            text: root.app?.name ?? ""
        }

        Parts.Words {
            width: parent.width
            look: root.look
            color: root.look.dim
            font.pixelSize: 13
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: root.app?.summary ?? ""
        }
    }

    // Nobody checks these: said wherever one can be installed
    Parts.Words {
        visible: root.app?.source === "aur"
        x: 18
        anchors.verticalCenter: get.verticalCenter
        width: get.x - x - 8
        look: root.look
        color: root.look.bad
        font.pixelSize: 12
        text: root.model.sourceName("aur")
    }

    Get {
        id: get

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 14
        model: root.model
        look: root.look
        ident: root.ident
    }
}
