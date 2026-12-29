// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Column {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null

    padding: 24
    spacing: 24

    Repeater {
        model: root.monitor ? [
            { title: root.monitor.tr("Default start page"), key: "startPage", choices: root.monitor.pages.map(p => [p, root.monitor.pageTitle(p)]) },
            { title: root.monitor.tr("Real time update speed"), key: "interval", choices: [[0.5, root.monitor.tr("High")], [1, root.monitor.tr("Normal")], [4, root.monitor.tr("Low")], [0, root.monitor.tr("Paused")]] }
        ] : []

        Column {
            id: option

            required property var modelData

            spacing: 10

            Words {
                ui: root.ui
                size: 14
                text: option.modelData.title
            }

            Row {
                spacing: 8

                Repeater {
                    model: option.modelData.choices

                    Pill {
                        required property var modelData

                        ui: root.ui
                        text: modelData[1]
                        current: root.monitor.options[option.modelData.key] === modelData[0]
                        onClicked: root.monitor.options[option.modelData.key] = modelData[0]
                    }
                }
            }
        }
    }
}
