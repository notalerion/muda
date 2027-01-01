// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    title: Tr.tr("Saved networks")
    Component.onCompleted: root.net?.readSaved()

    NoteText {
        text: root.net?.known.length === 0 ? Tr.tr("No saved networks") : ""
    }

    Group {
        first: true

        Repeater {
            model: root.net?.known ?? []

            FoldRow {
                id: saved

                required property var modelData

                icon: "bookmark"
                text: saved.modelData.ssid
                subtext: saved.modelData.autoconnect ? Tr.tr("Connects by itself") : Tr.tr("Only when you choose it")
                value: saved.modelData.ssid === root.net.ssid ? Tr.trCtx("Connected", "network connected") : ""
                trailingIcon: "chevron_right"
                onClicked: root.nState.openNetwork(saved.modelData.ssid, "")
            }
        }
    }
}
