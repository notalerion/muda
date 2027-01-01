// SPDX-License-Identifier: GPL-3.0-or-later
// From: ServiceRow.qml and PortRow.qml. What one can do with a service or a port
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts" as Parts

Flow {
    id: root

    property var ui: null
    property string ident: ""
    readonly property var model: ui.model

    spacing: 8

    Repeater {
        model: ScriptModel {
            values: root.model.buttons(root.ident)
        }

        Parts.Key {
            required property string modelData
            readonly property var deed: root.model.deed(root.ident, modelData)

            ui: root.ui
            enabled: !deed.off
            current: ["start", "web"].includes(modelData)
            text: ["log", "clear", "folder"].includes(modelData) ? deed.text : deed.says
            about: deed.says
            onClicked: deed.run()
        }
    }
}
