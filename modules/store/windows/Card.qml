// SPDX-License-Identifier: GPL-3.0-or-later
// A program in a list: icon in its field, name, one sentence, and the button at the lower right, as the Store has it
import QtQuick
import "kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string app: ""
    readonly property var card: ui.model.appById[app] ?? null

    function use(): void {
        root.ui.model.visit("app", root.app);
    }

    height: 92
    radius: 8
    color: mouse.pressed ? ui.cardPressed : mouse.containsMouse ? ui.cardHover : ui.card
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? ui.text : ui.cardStroke
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: card ? `${card.name}, ${ui.model.summaryOf(app)}` : ""
    Accessible.onPressAction: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()
    Keys.onSpacePressed: use()

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.use()
    }

    Rectangle {
        id: field

        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 68
        height: 68
        radius: 6
        color: root.ui.look.shade("tile", "#0dffffff", "#ffffff")
        border.color: root.ui.cardStroke

        AppIcon {
            anchors.centerIn: parent
            ui: root.ui
            size: 48
            framed: false
            source: root.card?.icon ?? ""
        }
    }

    Kit.Words {
        id: name

        x: 92
        y: 11
        width: parent.width - x - 12
        ui: root.ui
        size: 14
        strong: true
        text: root.card?.name ?? ""
    }

    Kit.Words {
        x: 92
        y: 33
        width: parent.width - x - 12
        ui: root.ui
        color: root.ui.dim
        text: root.ui.model.summaryOf(root.app)
    }

    Kit.Words {
        visible: root.card?.source === "aur"
        x: 92
        anchors.verticalCenter: action.verticalCenter
        width: action.x - x - 8
        ui: root.ui
        size: 11
        color: root.ui.warn
        text: root.ui.model.sourceName("aur")
    }

    Get {
        id: action

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 9
        ui: root.ui
        ident: root.app
    }
}
