// SPDX-License-Identifier: GPL-3.0-or-later
// One of several: options are [text, value]
pragma ComponentBehavior: Bound

import QtQuick

Flow {
    id: choice

    property var options: []
    property int chosen: 0
    readonly property var value: choice.options[choice.chosen]?.[1]

    property var kept
    onChosenChanged: choice.kept = choice.options[choice.chosen]?.[1]
    onOptionsChanged: {
        if (choice.kept !== undefined)
            choice.chosen = Math.max(0, choice.options.findIndex(o => JSON.stringify(o[1]) === JSON.stringify(choice.kept)));
    }

    spacing: 5

    Repeater {
        model: choice.options

        Push {
            required property var modelData
            required property int index

            least: 0
            room: 26
            implicitHeight: Style.shape.control - 2
            main: choice.chosen === index
            text: modelData[0]
            onClicked: choice.chosen = index
        }
    }
}
