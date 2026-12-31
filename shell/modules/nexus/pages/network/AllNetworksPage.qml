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
    property string only: ""

    function wanted(n: var): bool {
        return root.only === "" || (root.only === "known" ? n.known : root.only === "secured" ? n.secured : n.band === root.only);
    }

    title: Tr.tr("All networks")
    isSubPage: true
    Component.onCompleted: root.net?.watch(true)
    Component.onDestruction: root.net?.watch(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            ChipRow {
                label: Tr.trCtx("Filters", "network filter heading")
                choices: [
                    { text: Tr.tr("All"), value: "" },
                    { text: Tr.trCtx("Saved", "network filter"), value: "known" },
                    { text: Tr.trCtx("Secured", "network filter"), value: "secured" },
                    ...["2.4 GHz", "5 GHz", "6 GHz"].map(b => ({ text: b, value: b }))
                ]
                value: root.only
                onPicked: value => root.only = value
            }

            NetworkList {
                nState: root.nState
                net: root.net
                shown: (root.net?.networks ?? []).filter(root.wanted)
            }
        }
    }
}
