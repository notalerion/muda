// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// Add or change a VPN; which one: the key in nState.editingVpn, "" for a new one
PageBase {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    readonly property bool editing: root.nState.editingVpn !== ""
    readonly property int index: (root.net?.vpns ?? []).findIndex(v => v.key === root.nState.editingVpn)
    readonly property bool gone: root.editing && root.net !== null && root.index < 0
    readonly property var builtIn: ["wireguard", "tailscale", "netbird", "warp"]
    property string kind: "wireguard"
    readonly property bool own: root.kind === "own"
    readonly property bool complete: root.own ? [shown, start, stop].every(f => f.text.trim() !== "") : root.kind !== "wireguard" || card.text.trim() !== ""

    function words(text: string): var {
        return text.trim() === "" ? [] : text.trim().split(/\s+/);
    }

    function send(): void {
        if (!root.complete || root.gone)
            return;
        const old = root.editing ? root.net.vpns[root.index]?.own : null;
        const name = root.own ? (old && !root.builtIn.includes(old.name) ? old.name : shown.text.trim()) : root.kind;
        const data = {
            name,
            displayName: shown.text.trim() || name,
            interface: card.text.trim(),
            connectCmd: root.words(start.text),
            disconnectCmd: root.words(stop.text)
        };
        if (root.editing)
            root.net.changeVpn(root.index, data);
        else
            root.net.addVpn(data);
        root.nState.closeSubPage();
    }

    title: root.editing ? Tr.tr("Edit VPN provider") : Tr.tr("Add VPN provider")
    isSubPage: true
    onGoneChanged: {
        if (root.gone)
            root.nState.closeSubPage();
    }
    Component.onCompleted: {
        const old = root.editing ? root.net?.vpns[root.index]?.own : null;
        if (!old)
            return;
        root.kind = root.builtIn.includes(old.name) ? old.name : "own";
        shown.write(old.displayName || old.name);
        card.write(old.interface ?? "");
        start.write((old.connectCmd ?? []).join(" "));
        stop.write((old.disconnectCmd ?? []).join(" "));
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Group {
            first: true

            ChoiceRow {
                menuOnTop: true
                label: Tr.tr("Kind")
                choices: [["wireguard", "WireGuard"], ["tailscale", "Tailscale"], ["netbird", "NetBird"], ["warp", "WARP"], ["own", Tr.tr("Own commands")]].map(k => ({ text: k[1], value: k[0] }))
                value: root.kind
                onPicked: value => root.kind = value
            }

            TextFieldRow {
                id: shown

                label: Tr.tr("Display name")
                subtext: Tr.tr("Shown in the list")
                onAccepted: card.takeKeys()
            }

            TextFieldRow {
                id: card

                label: Tr.trCtx("Interface", "network interface")
                subtext: Tr.tr("Network interface (for WireGuard / status checks)")
                placeholderText: "wg0"
                onAccepted: start.takeKeys()
            }
        }

        Group {
            title: root.own ? Tr.tr("Own commands") : Tr.tr("Custom commands (optional)")

            TextFieldRow {
                id: start

                label: Tr.tr("Connect command")
                subtext: root.own ? "" : Tr.tr("Leave empty to use the built-in default")
                onAccepted: stop.takeKeys()
            }

            TextFieldRow {
                id: stop

                label: Tr.tr("Disconnect command")
                subtext: root.own ? "" : Tr.tr("Leave empty to use the built-in default")
                onAccepted: root.send()
            }
        }

        Group {
            visible: root.editing

            ConfirmRow {
                action: Tr.tr("Delete")
                question: Tr.tr("Press again")
                onConfirmed: {
                    if (!root.gone)
                        root.net.removeVpn(root.index);
                }
            }
        }

        FormButtons {
            nState: root.nState
            accept: root.editing ? Tr.trCtx("Save", "button") : Tr.trCtx("Add", "button")
            ready: root.complete
            onAccepted: root.send()
        }
    }
}
