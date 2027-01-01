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

    Choices {
        enabled: !root.security?.busy
        model: (root.security?.modes ?? []).map(m => ({ text: m.title, value: m.name }))
        chosen: root.security?.mode
        onPicked: value => root.security.setMode(value)
    }

    WText {
        Layout.fillWidth: true
        Layout.margins: 12
        wrapMode: Text.Wrap
        text: root.security?.error || root.security?.sentence || ""
        color: root.security?.error || root.security?.trouble ? Looks.colors.danger : Looks.colors.subfg
    }
}
