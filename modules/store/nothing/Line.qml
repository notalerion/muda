// SPDX-License-Identifier: GPL-3.0-or-later
// One program: a quiet line, for the rows of home, the search, the library, the downloads and my apps
import QtQuick
import "parts/parts" as Dots

Rectangle {
    id: root

    property var ui: null
    property string ident: ""
    property var app: ui.model.appById[ident] ?? null
    property string under: app?.source === "aur" ? `${ui.model.sourceName("aur")}. ${app.summary}` : ui.model.summaryOf(ident)
    property bool wrong: false
    property bool get: true
    default property alias end: end.data
    signal clicked

    implicitHeight: 72
    radius: 16
    color: mouse.containsMouse ? ui.hover : "transparent"
    border.width: activeFocus ? 1 : 0
    border.color: ui.text
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${app?.name ?? ident}. ${under}`
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Picture {
        x: 14
        y: 14
        width: 44
        height: 44
        ui: root.ui
        alive: mouse.containsMouse
        source: root.app?.icon ?? ""
        letter: root.app?.name ?? root.ident
    }

    Column {
        x: 74
        anchors.verticalCenter: parent.verticalCenter
        width: end.x - x - 12
        spacing: 3

        Dots.Words {
            width: parent.width
            ui: root.ui
            size: 15
            text: root.app?.name ?? root.ident
        }

        Dots.Words {
            visible: text !== ""
            width: parent.width
            ui: root.ui
            size: 12
            wrapMode: Text.Wrap
            maximumLineCount: 2
            color: root.wrong ? root.ui.red : root.ui.dim
            text: root.under
        }
    }

    Row {
        id: end

        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Get {
            visible: root.get
            ui: root.ui
            ident: root.ident
        }
    }
}
