// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A card with a long choice at the right: time zone, language, font
LinkRow {
    id: root

    property alias choices: box.choices
    property alias value: box.value
    property alias otherText: box.otherText
    property alias verb: box.verb

    signal picked(value: var)

    arrow: false

    PickBox {
        id: box

        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        onPicked: v => root.picked(v)
    }
}
