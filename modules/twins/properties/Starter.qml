// SPDX-License-Identifier: GPL-3.0-or-later
// The page Shortcut: what an app starts
import QtQuick
import Quickshell
import "../kit"

Column {
    id: root

    required property var ui
    readonly property var app: ui.item?.app ?? null

    Item {
        width: parent.width
        height: 44

        Picture {
            size: 32
            mipmap: true
            names: root.ui.pictures
        }

        Words {
            x: 82
            y: 9
            width: parent.width - 82
            ui: root.ui
            text: root.app?.name ?? ""
        }
    }

    Etched { ui: root.ui }

    Fact {
        ui: root.ui
        name: root.ui.tr("Target type:")
        value: root.ui.tr("Application")
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("Target:")
        value: root.app?.exec ?? ""
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("Shortcut file:")
        value: root.app?.file ?? ""
    }

    Etched { ui: root.ui }

    PushButton {
        ui: root.ui
        text: root.ui.tr("Open File Location")
        onClicked: Quickshell.execDetached([Quickshell.shellPath("../files/open"), "--select", root.app.file])
    }
}
