// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Settings > System > Troubleshoot > Other troubleshooters
Page {
    id: root

    readonly property var care: root.services?.care ?? null

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Most frequent")
    }
    Repeater {
        model: root.care?.areas.slice(0, 3) ?? []
        delegate: runRow
    }
    Heading {
        page: root
        text: root.tr("Other")
    }
    Repeater {
        model: root.care?.areas.slice(3) ?? []
        delegate: runRow
    }

    Component {
        id: runRow

        ButtonRow {
            required property var modelData

            page: root
            icon: ({ print: "printer" })[modelData.icon] ?? modelData.icon
            title: modelData.title
            sub: modelData.sub
            button: root.tr("Run")
            onPressed: {
                root.care.look(modelData.id);
                root.go(1101, -1);
            }
        }
    }

    ErrorLabel {
        page: root
        text: root.care?.available === false ? root.tr("The module care is not here.") : ""
    }
}
