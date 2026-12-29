// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

// A card with a choice at the right. choices: [{ text, value }]
Rectangle {
    id: root

    property var page: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    property var choices: []
    property var value: null
    property string otherText: ""

    signal picked(value: var)

    width: root.page?.width ?? 0
    height: row.implicitHeight
    // An open list lies over the cards below
    z: row.expanded ? 10 : 0
    radius: root.page?.kit?.cardRadius ?? 4
    color: root.page?.kit?.cardColor ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    SelectRow {
        id: row

        anchors.fill: parent
        kit: root.page?.kit ?? null
        control: QtObject {
            readonly property string label: root.title
            readonly property string subtext: root.sub
            readonly property string icon: root.icon
            readonly property var menuItems: root.choices
            readonly property var active: root.choices.find(c => c.value === root.value) ?? null
            readonly property string fallbackText: root.otherText

            function selected(item: var): void {
                root.picked(item.value);
            }
        }
    }
}
