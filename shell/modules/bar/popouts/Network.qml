pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property PopoutState popouts

    property bool wired: false
    readonly property var net: SettingsKit.services?.network ?? null
    readonly property bool scanning: Boolean(root.net?.scanning)
    readonly property var all: root.wired ? (root.net?.cards ?? []).filter(c => c.kind === "ethernet").sort((a, b) => (b.connected - a.connected) || a.id.localeCompare(b.id)).map(c => ({
                key: c.id,
                icon: "cable",
                locked: false,
                on: c.connected,
                busy: c.connecting
            })) : (root.net?.networks ?? []).map(n => ({
                key: n.ssid,
                icon: Icons.getNetworkIcon(n.strength),
                locked: n.secured,
                on: n.active,
                busy: n.connecting,
                needsKey: n.needsKey
            }))

    function press(row: var): void {
        if (!row)
            return;
        if (root.wired)
            return root.net.setCard(row.key, !row.on);
        if (row.on)
            return root.net.disconnect();
        const popouts = root.popouts;
        const ask = () => {
            if (!popouts.hasCurrent || popouts.currentName !== "network")
                return;
            popouts.passwordSsid = row.key;
            popouts.currentName = "wirelesspassword";
        };
        if (row.needsKey)
            ask();
        else
            NetworkConnection.handleConnect(row.key, ask);
    }

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth

    StyledText {
        Layout.topMargin: Tokens.padding.medium
        Layout.rightMargin: Tokens.padding.extraSmall
        text: root.wired ? Tr.tr("Ethernet") : Tr.tr("Wireless")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    SwitchLine {
        visible: !root.wired
        text: Tr.trCtx("Enabled", "toggle label")
        checked: Nmcli.wifiEnabled
        disabled: ["service", "adapter", "switch"].includes(root.net?.wifiProblem ?? "service")
        onToggled: on => root.net.setWifi(on)
    }

    StyledText {
        Layout.topMargin: Tokens.spacing.small
        Layout.rightMargin: Tokens.padding.extraSmall
        text: root.wired ? Tr.trN("%n device available", "%n devices available", root.all.length) : Tr.trN("%n network available", "%n networks available", root.all.length)
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.body.small
    }

    Repeater {
        model: ScriptModel {
            values: root.all.slice(0, 8).map(r => r.key)
        }

        LinkRow {
            id: line

            required property string modelData
            readonly property var row: root.all.find(r => r.key === line.modelData) ?? null

            on: Boolean(line.row?.on)
            busy: Boolean(line.row?.busy)
            disabled: !root.wired && !root.net?.wifiEnabled
            onPressed: root.press(line.row)

            MaterialIcon {
                text: line.row?.icon ?? ""
                color: line.on ? Colours.palette.primary : Colours.palette.onSurfaceVariant
            }

            MaterialIcon {
                visible: Boolean(line.row?.locked)
                text: "lock"
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                Layout.leftMargin: Tokens.spacing.extraSmall
                Layout.rightMargin: Tokens.spacing.extraSmall
                Layout.fillWidth: true
                text: line.modelData
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font: Tokens.font.body.builders.medium.weight(line.on ? Font.Medium : Font.Normal).build()
                color: line.on ? Colours.palette.primary : Colours.palette.onSurface
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: Boolean(root.net?.connected) && root.net.online === false && root.wired === (root.net.link === "ethernet")
        text: root.net?.internetText ?? ""
        color: Colours.palette.onSurfaceVariant
        wrapMode: Text.Wrap
        font: Tokens.font.body.small
    }

    TextButton {
        Layout.fillWidth: true
        visible: Boolean(root.net?.canSignIn) && root.wired === (root.net.link === "ethernet")
        disabled: Boolean(root.net?.portalOpen)
        type: TextButton.Tonal
        verticalPadding: Tokens.padding.extraSmall
        text: Tr.tr("Open sign-in page")
        onClicked: root.net.openPortal()
    }

    StyledRect {
        visible: !root.wired
        Layout.topMargin: Tokens.spacing.small
        Layout.fillWidth: true
        implicitHeight: rescanBtn.implicitHeight + Tokens.padding.small

        radius: Tokens.rounding.full
        color: Colours.palette.primaryContainer

        StateLayer {
            color: Colours.palette.onPrimaryContainer
            disabled: root.scanning || !root.net?.wifiEnabled
            onClicked: root.net.rescan()
        }

        RowLayout {
            id: rescanBtn

            anchors.centerIn: parent
            spacing: Tokens.spacing.small
            opacity: root.scanning ? 0 : 1

            MaterialIcon {
                id: scanIcon

                Layout.topMargin: Math.round(fontInfo.pointSize * 0.0575)
                animate: true
                text: "wifi_find"
                color: Colours.palette.onPrimaryContainer
            }

            StyledText {
                Layout.topMargin: -Math.round(scanIcon.fontInfo.pointSize * 0.0575)
                text: Tr.tr("Rescan networks")
                color: Colours.palette.onPrimaryContainer
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        CircularIndicator {
            anchors.centerIn: parent
            strokeWidth: Tokens.padding.extraSmall / 2
            bgColour: "transparent"
            implicitSize: parent.implicitHeight - Tokens.padding.large
            running: root.scanning
        }
    }

    SettingsButton {
        popouts: root.popouts
        page: "network"
    }
}
