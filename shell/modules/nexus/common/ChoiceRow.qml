// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components.controls

// A row with a choice. choices: [{ text, value, icon }]; `icon` may be missing
SelectRow {
    id: root

    property var choices: []
    property var value: null

    signal picked(value: var)

    menuItems: items.instances
    active: items.instances.find(i => i.modelData.value === root.value) ?? null
    onSelected: item => root.picked(root.choices[root.menuItems.indexOf(item)].value)

    readonly property Variants items: Variants {
        id: items

        model: root.choices

        MenuItem {
            required property var modelData

            text: modelData.text
            icon: modelData.icon ?? ""
        }
    }
}
