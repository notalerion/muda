// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Several of a few things: one stays at least. choices: [{ text, value }], values: the chosen ones
Item {
    id: root

    property var kit: null
    property string title: ""
    property var choices: []
    property var values: []
    readonly property bool all: root.choices.every(c => root.values.includes(c.value))

    signal picked(values: var)

    width: parent?.width ?? 0
    height: pills.y + pills.height + 16

    component Chip: Pill {
        property bool on: false

        kit: root.kit
        color: on || over ? ink : "transparent"
        textColor: on || over ? (root.kit?.cardColor ?? "#0e0e0e") : ink
    }

    Text {
        id: head

        x: 18
        y: 16
        width: parent.width - 36
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.kit?.fg ?? "#f2f2f2"
        font.family: root.kit?.fontFamily ?? "Space Grotesk"
        font.pixelSize: 14
    }
    Flow {
        id: pills

        x: 18
        y: head.y + head.height + 12
        width: parent.width - 36
        spacing: 8

        Chip {
            text: root.kit?.tr("All") ?? "All"
            on: root.all
            onClicked: root.picked(root.all ? [root.choices[0].value] : root.choices.map(c => c.value))
        }
        Repeater {
            model: root.choices

            Chip {
                id: one

                required property var modelData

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
