// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var security: SettingsKit.services?.security ?? null
    readonly property var leak: root.security?.leak ?? null

    title: Tr.tr("Check this computer")
    isSubPage: true
    Component.onCompleted: root.security?.check()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.security?.checks ? "" : Tr.tr("One moment...")
        }

        Repeater {
            model: root.security?.checks ?? []

            InfoRow {
                required property var modelData
                required property int index
                readonly property var words: root.security.checkText(modelData)

                first: index === 0
                last: index === root.security.checks.length - 1
                icon: modelData.good === null ? "info" : modelData.good ? "check_circle" : "warning"
                iconColour: modelData.good === null ? Colours.palette.onSurfaceVariant : modelData.good ? Colours.palette.success : Colours.palette.error
                label: words.title
                subtext: words.sub
                value: ""
            }
        }

        SectionHeader {
            text: Tr.tr("Does the tunnel leak?")
        }

        RowButton {
            first: true
            last: !root.leak?.verdict
            icon: "travel_explore"
            text: root.leak?.waiting ? Tr.tr("One moment...") : Tr.tr("Test now")
            subtext: Tr.tr("Asks two public addresses, am.i.mullvad.net and whoami.akamai.net, directly and through the tunnel")
            disabled: !root.security?.installed || root.security.tunnel === "" || root.security.busy
            onClicked: root.security.testLeak("")
        }

        InfoRow {
            visible: Boolean(root.leak?.verdict)
            icon: root.leak?.verdict === "good" ? "check_circle" : "warning"
            iconColour: root.leak?.verdict === "good" ? Colours.palette.success : Colours.palette.error
            label: root.security?.verdict(root.leak) ?? ""
            value: ""
        }

        InfoRow {
            visible: Boolean(root.leak?.verdict)
            label: Tr.tr("Directly")
            value: root.leak?.direct?.ip ? `${root.leak.direct.ip} ${root.leak.direct.country}` : Tr.tr("No answer")
        }

        InfoRow {
            visible: Boolean(root.leak?.verdict)
            last: true
            label: root.leak?.tunnel ?? ""
            value: root.leak?.inside?.ip ? `${root.leak.inside.ip} ${root.leak.inside.country}` : Tr.tr("No answer")
        }

        NoteText {
            bad: true
            text: root.security?.error ?? ""
        }
    }
}
