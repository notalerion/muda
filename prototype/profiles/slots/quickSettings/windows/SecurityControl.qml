// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// The modes of the security, and what the chosen one means now
ControlPage {
    id: root

    readonly property var security: root.services?.security ?? null

    Component.onCompleted: root.security?.refresh()

    title: root.tr("Windows Security")
    settingsText: root.tr("More security settings")
    settingsPage: "security"
    fills: false

    Repeater {
        model: root.security?.modes ?? []

        delegate: WChoiceButton {
            required property var modelData

            Layout.fillWidth: true
            enabled: !root.security?.busy
            text: modelData.title
            checked: modelData.name === root.security?.mode
            onClicked: root.security.setMode(modelData.name)
        }
    }

    WText {
        Layout.fillWidth: true
        Layout.margins: 12
        wrapMode: Text.Wrap
        text: root.security?.error || root.security?.sentence || ""
        color: root.security?.error || root.security?.trouble ? Looks.colors.danger : Looks.colors.subfg
    }
}
