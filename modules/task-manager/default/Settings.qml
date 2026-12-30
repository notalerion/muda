// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Settings.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
pragma ComponentBehavior: Bound

import QtQuick
import "parts"

Item {
    id: root

    property var ui: null
    readonly property var look: ui?.look ?? null
    readonly property var monitor: ui?.monitor ?? null

    Column {
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 2

        Repeater {
            model: root.monitor ? [
                { title: root.monitor.tr("Default start page"), key: "startPage", choices: root.monitor.pages.map(p => [p, root.monitor.pageTitle(p)]) },
                { title: root.monitor.tr("Real time update speed"), key: "interval", choices: [[0.5, root.monitor.tr("High")], [1, root.monitor.tr("Normal")], [4, root.monitor.tr("Low")], [0, root.monitor.tr("Paused")]] }
            ] : []

            Rectangle {
                id: option

                required property var modelData
                required property int index

                width: parent.width
                height: 92
                topLeftRadius: index === 0 ? 24 : 4
                topRightRadius: topLeftRadius
                bottomLeftRadius: index === 1 ? 24 : 4
                bottomRightRadius: bottomLeftRadius
                color: root.look.tone("surfaceContainer", "#1c2024", "#ecedf6")

                Words {
                    x: 20
                    y: 12
                    look: root.look
                    strong: true
                    text: option.modelData.title
                }

                Row {
                    x: 16
                    y: 40
                    spacing: 4

                    Repeater {
                        model: option.modelData.choices

                        Press {
                            required property var modelData

                            look: root.look
                            tonal: true
                            text: modelData[1]
                            chosen: root.monitor.options[option.modelData.key] === modelData[0]
                            onClicked: root.monitor.options[option.modelData.key] = modelData[0]
                        }
                    }
                }
            }
        }
    }
}
