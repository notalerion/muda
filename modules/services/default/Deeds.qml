// SPDX-License-Identifier: GPL-3.0-or-later
// From: ServiceRow.qml and PortRow.qml. What one can do with a service or a port
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Flow {
    id: root

    property var model: null
    property var look: null
    property string ident: ""

    spacing: 8

    Repeater {
        model: ScriptModel {
            values: root.model.buttons(root.ident)
        }

        Press {
            id: one

            required property string modelData
            readonly property var deed: root.model.deed(root.ident, modelData)

            look: root.look
            enabled: !deed.off
            filled: ["start", "stop", "web"].includes(modelData)
            tonal: !filled
            chosen: deed.on
            icon: ({ start: "play_arrow", stop: "stop", restart: "restart_alt", log: "article", clear: "done", boot: deed.on ? "check" : "power_settings_new", pin: "star", folder: "folder_open",
                    web: "open_in_new", address: "content_copy", service: "arrow_forward", end: "close" })[modelData]
            iconFill: modelData === "pin" && deed.on ? 1 : 0
            Accessible.checkable: modelData === "boot"
            Accessible.checked: deed.on
            text: ["pin", "folder"].includes(modelData) ? "" : deed.text
            says: deed.says
            onClicked: deed.run()

            Binding on ink {
                when: one.modelData === "end"
                value: root.look.bad
            }
        }
    }
}
