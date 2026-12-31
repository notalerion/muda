// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    title: Tr.tr("Saved networks")
    isSubPage: true
    Component.onCompleted: root.net?.readSaved()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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
}
