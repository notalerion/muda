// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Card {
    id: root

    property string title: ""
    property string sub: ""
    default property alias rows: list.data

    pad: 20

    Column {
        id: list

        width: parent.width

        Label {
            page: root.page
            width: parent.width
            text: root.title
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
        Label {
            page: root.page
            width: parent.width
            text: root.sub
            soft: true
            bottomPadding: 10
        }
    }
}
