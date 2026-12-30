// SPDX-License-Identifier: GPL-3.0-or-later
// Small label, value below it, in columns. facts: [[label, value], ...]; empty ones are left out
pragma ComponentBehavior: Bound

import QtQuick
import "parts" as Parts

Flow {
    id: root

    property var ui: null
    property var facts: []
    readonly property var full: facts.filter(f => f[1])
    readonly property int columns: Math.max(2, Math.floor(width / 150))

    spacing: 0

    Repeater {
        model: root.full.length

        Item {
            id: fact

            required property int index
            readonly property var what: root.full[index] ?? ["", ""]
            readonly property int span: words.implicitWidth > root.width / root.columns - 16 ? 2 : 1

            width: Math.floor(root.width / root.columns) * span
            height: 42
            Accessible.role: Accessible.StaticText
            Accessible.name: `${what[0]}: ${what[1]}`

            Parts.Words {
                width: parent.width - 12
                ui: root.ui
                size: 11
                mono: true
                color: root.ui.dim
                text: fact.what[0]
            }

            Parts.Words {
                id: words

                y: 16
                width: parent.width - 12
                ui: root.ui
                text: fact.what[1]
            }
        }
    }
}
