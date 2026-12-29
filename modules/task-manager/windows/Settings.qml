// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null

    Column {
        x: 16
        y: 16
        width: Math.min(700, parent.width - 32)
        spacing: 4

        Repeater {
            model: root.monitor ? [
                { title: root.monitor.tr("Default start page"), about: root.monitor.tr("The page you see when Task Manager opens"), key: "startPage",
                    choices: root.monitor.pages.map(p => [p, root.monitor.pageTitle(p)]) },
                { title: root.monitor.tr("Real time update speed"), about: root.monitor.tr("How often the numbers change"), key: "interval",
                    choices: [[0.5, root.monitor.tr("High")], [1, root.monitor.tr("Normal")], [4, root.monitor.tr("Low")], [0, root.monitor.tr("Paused")]] }
            ] : []

            Rectangle {
                id: card

                required property var modelData
                readonly property var value: root.monitor.options[modelData.key]

                width: parent.width
                height: 68
                radius: 4
                color: root.ui.dark ? "#2b2b2b" : "#fbfbfb"
                border.color: root.ui.dark ? "#1d1d1d" : "#e5e5e5"

                Column {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter

                    Words {
                        ui: root.ui
                        size: 14
                        text: card.modelData.title
                    }

                    Words {
                        ui: root.ui
                        color: root.ui.dim
                        text: card.modelData.about
                    }
                }

                Rectangle {
                    id: box

                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 150
                    height: 32
                    radius: 4
                    color: root.ui.dark ? (boxMouse.containsMouse ? "#3a3a3a" : "#343434") : (boxMouse.containsMouse ? "#f6f6f6" : "#fefefe")
                    border.color: root.ui.stroke

                    Words {
                        x: 11
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 14
                        text: card.modelData.choices.find(c => c[0] === card.value)?.[1] ?? ""
                    }

                    Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 11
                        anchors.verticalCenter: parent.verticalCenter
                        size: 12
                        name: "chevron-down"
                        color: root.ui.dim
                    }

                    MouseArea {
                        id: boxMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: choices.popup(0, 0)
                    }

                    TaskMenu {
                        id: choices

                        ui: root.ui
                        width: 150
                        entries: card.modelData.choices.map(c => [c[1], () => root.monitor.options[card.modelData.key] = c[0]])
                    }
                }
            }
        }
    }
}
