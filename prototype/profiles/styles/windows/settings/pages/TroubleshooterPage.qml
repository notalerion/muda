// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// One troubleshooter: steps as they are known, repair with one click, what was done
Page {
    id: root

    readonly property var care: root.services?.care ?? null
    readonly property bool busy: ["looking", "repairing"].includes(root.care?.phase)

    Component.onDestruction: root.care?.leave()

    Label {
        page: root
        text: root.care?.current?.title ?? ""
        font.pixelSize: 20
        font.weight: Font.DemiBold
    }
    Label {
        page: root
        width: parent.width
        wrapMode: Text.Wrap
        text: root.care?.verdict ?? ""
        bottomPadding: 8
    }
    Row {
        spacing: 8
        bottomPadding: 12

        PushButton {
            page: root
            primary: true
            visible: !root.busy && (root.care?.repairable.length ?? 0) > 0 && !root.care.again
            text: root.tr("Repair")
            onClicked: root.care.repair(null)
        }
        PushButton {
            page: root
            enabled: !root.busy
            text: root.tr("Look again")
            onClicked: root.care.look(root.care.area)
        }
        PushButton {
            page: root
            text: root.care?.area === "slow" ? root.tr("Task Manager") : root.tr("Open its settings")
            onClicked: {
                if (root.care.area === "slow")
                    root.services.session.execApp("taskManager");
                else
                    root.go(root.kit.table.pageIndex(root.care.current.page), -1);
            }
        }
    }

    Repeater {
        model: root.care?.did ?? []

        LinkRow {
            required property var modelData

            page: root
            arrow: false
            enabled: true
            icon: modelData.good ? "build" : "error"
            title: modelData.text
        }
    }
    Heading {
        page: root
        text: root.tr("What was looked at")
    }
    Repeater {
        model: root.care?.steps ?? []

        ButtonRow {
            id: step

            required property var modelData
            // Worth knowing, and can be switched on by itself
            readonly property bool extra: step.modelData.state === "note" && step.modelData.fix !== ""

            page: root
            icon: ({ good: "check", bad: "error" })[step.modelData.state] ?? "info"
            title: step.modelData.title
            sub: step.modelData.sub
            button: step.extra ? root.tr("Repair") : ""
            ready: step.extra && !root.busy
            onPressed: root.care.repair([step.modelData.fix])
        }
    }
}
