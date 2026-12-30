// SPDX-License-Identifier: GPL-3.0-or-later
// A card of the page of a program: title and what is under it
import QtQuick
import "kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string title: ""
    default property alias inside: inside.data

    width: parent?.width ?? 0
    height: inside.y + inside.height + 18
    radius: 8
    color: ui.card
    border.color: ui.cardStroke

    Kit.Words {
        id: head

        visible: root.title !== ""
        x: 18
        y: 15
        width: parent.width - 36
        ui: root.ui
        size: 16
        strong: true
        text: root.title
        Accessible.role: Accessible.Heading
    }

    Column {
        id: inside

        x: 18
        y: root.title ? 48 : 18
        width: parent.width - 36
        spacing: 10
    }
}
