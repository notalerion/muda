// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."

Item {
    id: root

    property var kit: null
    property string title: ""
    property var choices: []
    property var values: []
    readonly property bool all: root.choices.every(c => root.values.includes(c.value))

    signal picked(values: var)

    width: parent?.width ?? 0
    height: pills.y + pills.height + 18

    GlyphLabel {
        id: head

        width: parent.width
        text: root.title
        elide: Text.ElideRight
        color: root.kit?.subfg ?? "#8c8c8c"
    }
    Flow {
        id: pills

        y: head.height + 12
        width: parent.width
        spacing: 8

        Pill {
            kit: root.kit
            text: root.kit?.tr("All") ?? "All"
            on: root.all
            onClicked: root.picked(root.all ? [root.choices[0].value] : root.choices.map(c => c.value))
        }
        Repeater {
            model: root.choices

            Pill {
                id: one

                required property var modelData

                kit: root.kit
                text: one.modelData.text
                on: root.values.includes(one.modelData.value)
                onClicked: {
                    const next = root.choices.map(c => c.value).filter(v => root.values.includes(v) !== (v === one.modelData.value));
                    if (next.length > 0)
                        root.picked(next);
                }
            }
        }
    }
}
