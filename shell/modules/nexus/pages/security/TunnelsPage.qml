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
    readonly property bool installed: Boolean(root.security?.installed)
    property string name: ""

    title: Tr.tr("Tunnels")
    isSubPage: true
    Component.onCompleted: root.security?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: Tr.tr("An app in a tunnel has no other way out: when the tunnel is down, the app has no internet.")
        }

        NoteText {
            bad: true
            text: root.security?.error ?? ""
        }

        Group {
            Repeater {
                model: root.security?.tunnels ?? []

                ConfirmRow {
                    required property var modelData

                    icon: modelData.up ? "vpn_key" : "vpn_key_off"
                    iconLabel.color: modelData.up && !modelData.answers ? Colours.palette.error : Colours.palette.onSurfaceVariant
                    action: modelData.name
                    question: Tr.tr("Press again to remove %1").arg(modelData.name)
                    subtext: root.security.wayOfTunnel(modelData)
                    trailingIcon: "delete"
                    onConfirmed: root.security.removeTunnel(modelData.name)
                }
            }
        }

        Group {
            title: Tr.tr("Add one")

            TextFieldRow {
                enabled: root.installed
                label: Tr.tr("Name")
                subtext: Tr.tr("Small letters and numbers. For a mail account: mail- and its name")
                maximumLength: 15
                onValueEdited: value => root.name = value
            }

            RowButton {
                icon: "upload_file"
                text: Tr.tr("Choose the file of your provider")
                subtext: Tr.tr("WireGuard, .conf. Mullvad and Proton VPN give it on their site; every file is for one tunnel only")
                disabled: !root.installed || root.name === "" || root.security.busy
                onClicked: root.security.pickTunnel(root.name)
            }

            RowButton {
                icon: "redeem"
                text: Tr.tr("Free one without an account")
                subtext: root.security?.tools.wgcf ? Tr.tr("Cloudflare WARP. By this you accept its terms; Cloudflare sees your address") : Tr.tr("Cloudflare WARP; needs wgcf, which is not installed")
                disabled: !root.installed || !root.security.tools.wgcf || root.security.busy
                onClicked: root.security.freeTunnel()
            }
        }

        Group {
            title: Tr.tr("How they are used")

            ChoiceRow {
                enabled: root.security?.usable.length > 0
                icon: "vpn"
                label: Tr.tr("The usual tunnel")
                choices: root.security?.tunnelChoices ?? []
                value: root.security?.tunnel
                onPicked: value => root.security.setOption("tunnel", value)
            }

            ChoiceRow {
                enabled: root.installed
                icon: "vpn"
                label: Tr.tr("The whole computer through")
                subtext: Tr.tr("Then nothing leaves any other way, not even printers of your network")
                choices: root.security?.everythingChoices ?? []
                value: root.security?.everything
                onPicked: value => root.security.setSystem("everything", value)
            }

            ChoiceRow {
                enabled: root.security?.tunnels.length > 1
                menuOnTop: true
                icon: "vpn"
                label: Tr.tr("One more tunnel around all")
                subtext: Tr.tr("Then the inner one does not see your address. Slower")
                choices: root.security?.outerChoices ?? []
                value: root.security?.system.outer || "off"
                onPicked: value => root.security.setSystem("outer", value)
            }
        }
    }
}
