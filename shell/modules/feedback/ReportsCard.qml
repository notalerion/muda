// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

CornerCard {
    id: root

    readonly property var diag: SettingsKit.services?.diagnostics ?? null

    name: "muda-reports"
    title: root.diag?.agreed(Tr.tr("Help to repair Muda")) ?? ""
    lasts: 120000
    waits: SettingsKit.services?.whatsNew?.open ?? false
    onClosed: root.diag.telling = false

    body: Column {
        spacing: 16

        LookRow {
            width: parent.width
            toggle: true
            title: root.diag?.aloneTitle ?? ""
            chosen: root.diag?.sendsAlone ?? false
            onClicked: root.diag.setSendsAlone(!root.diag.sendsAlone)
        }
        LookText {
            width: parent.width
            soft: true
            text: `${root.diag?.aloneText ?? ""} ${root.diag?.agreed(Tr.tr("What was sent is in Settings, Privacy, Diagnostics.")) ?? ""}`
        }
        LookText {
            width: parent.width
            visible: Boolean(root.diag?.aloneLost)
            text: root.diag?.message ?? ""
        }
        LookButton {
            anchors.right: parent.right
            text: Tr.tr("OK")
            onClicked: root.diag.heardAlone()
        }
    }
}
