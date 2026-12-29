// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import ".."

// A card that only tells something
Rectangle {
    id: root

    property var page: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    property string value: ""

    width: root.page?.width ?? 0
    height: row.implicitHeight
    radius: root.page?.kit?.cardRadius ?? 4
    color: root.page?.kit?.cardColor ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    InfoRow {
        id: row

        anchors.fill: parent
        kit: root.page?.kit ?? null
        control: QtObject {
            readonly property string icon: root.icon
            readonly property string label: root.title
            readonly property string subtext: root.sub
            readonly property string value: root.value
        }
    }
}
