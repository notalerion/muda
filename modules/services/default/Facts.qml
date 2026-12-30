// SPDX-License-Identifier: GPL-3.0-or-later
// Small figures with their name above, as many in a row as fit. facts: [[name, value], ...]
pragma ComponentBehavior: Bound

import QtQuick

Flow {
    id: root

    property var look: null
    property var facts: []
    readonly property int across: Math.max(1, Math.floor((width + spacing) / 170))

    spacing: 12

    Repeater {
        model: root.facts.length

        Column {
            id: fact

            required property int index
            readonly property var pair: root.facts[index] ?? ["", ""]

            width: Math.floor((root.width - root.spacing * (root.across - 1)) / root.across)
            spacing: 2

            Words {
                width: parent.width
                look: root.look
                color: root.look.dim
                font.pixelSize: 12
                text: fact.pair[0]
            }

            Words {
                width: parent.width
                look: root.look
                text: fact.pair[1]
                Accessible.name: `${fact.pair[0]}: ${fact.pair[1]}`
            }
        }
    }
}
