// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Step by step, and one button that repairs
Column {
    id: root

    property var kit: null
    property var services: null
    readonly property var care: root.services?.care ?? null

    signal opened(view: string)

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }
    readonly property bool busy: ["looking", "repairing"].includes(root.care?.phase)

    Component.onDestruction: root.care?.leave()

    Column {
        width: parent.width

        Text {
            x: 18
            width: parent.width - 36
            text: root.care?.current?.title ?? ""
            wrapMode: Text.Wrap
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 40
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }
        Words {
            kit: root.kit
            text: root.care?.verdict ?? ""
            font.pixelSize: 14
        }
        Row {
            x: 18
            spacing: 8

            Pill {
                kit: root.kit
                visible: !root.busy && (root.care?.repairable.length ?? 0) > 0 && !root.care.again
                text: root.tr("Repair")
                onClicked: root.care.repair(null)
            }
            Pill {
                kit: root.kit
                enabled: !root.busy
                text: root.tr("Look again")
                onClicked: root.care.look(root.care.area)
            }
            Pill {
                kit: root.kit
                visible: root.care?.area === "slow"
                text: root.tr("Task Manager")
                onClicked: root.services.session.execApp("taskManager")
            }
        }
    }
    Group {
        kit: root.kit
        visible: (root.care?.did.length ?? 0) > 0
        title: root.tr("Done")

        Repeater {
            model: root.care?.did ?? []

            Line {
                required property var modelData

                kit: root.kit
                icon: modelData.good ? "build" : "error"
                title: modelData.text
            }
        }
    }
    Group {
        kit: root.kit
        title: root.tr("What was looked at")

        Repeater {
            model: root.care?.steps ?? []

            Line {
                id: step

                required property var modelData

                kit: root.kit
                icon: ({ good: "check", bad: "error" })[step.modelData.state] ?? "info"
                bad: step.modelData.state === "bad"
                title: step.modelData.title
                sub: step.modelData.sub
                actions: step.modelData.state === "note" && step.modelData.fix !== "" ? [{ text: root.tr("Repair"), off: root.busy, run: () => root.care.repair([step.modelData.fix]) }] : []
            }
        }
    }
}
