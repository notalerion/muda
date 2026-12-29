// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A choice inside an Expander. choices: [{ text, value }]
InnerRow {
    id: root

    property var choices: []
    property var value: null
    property string otherText: ""

    signal picked(value: var)

    z: row.expanded ? 10 : 0

    SelectRow {
        id: row

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 280
        // Its own margins leave room for the box only from here on
        height: 56
        kit: root.page?.kit ?? null
        control: QtObject {
            readonly property var menuItems: root.choices
            readonly property var active: root.choices.find(c => c.value === root.value) ?? null
            readonly property string fallbackText: root.otherText

            function selected(item: var): void {
                root.picked(item.value);
            }
        }
    }
}
