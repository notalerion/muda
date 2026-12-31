// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// What the second screen shows
ControlPage {
    id: root

    title: root.tr("Project")
    settingsText: root.tr("More display settings")
    settingsPage: "display"
    fills: false

    Repeater {
        model: [
            { mode: "first", icon: "laptop", text: root.tr("PC screen only") },
            { mode: "duplicate", icon: "project", text: root.tr("Duplicate") },
            { mode: "extend", icon: "project", text: root.tr("Extend") },
            { mode: "second", icon: "desktop", text: root.tr("Second screen only") }
        ]

        delegate: WChoiceButton {
            required property var modelData

            Layout.fillWidth: true
            implicitHeight: 48
            checked: root.services?.system.displayMode === modelData.mode
            text: modelData.text
            icon.name: modelData.icon
            onClicked: root.services.displays.tryMode(modelData.mode)
        }
    }
}
