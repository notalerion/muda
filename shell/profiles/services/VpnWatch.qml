// SPDX-License-Identifier: GPL-3.0-or-later
// One notice when a VPN ended by itself, with what that means and a way back. It never connects without a press.
// New: looked at nm-applet, which says it without the way back
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services

Scope {
    id: root

    required property var network
    required property var security

    readonly property int shortGap: 20000
    readonly property int shortGapOnceTold: 120000
    readonly property int steadyAfter: 600000

    // { key, name, on, unsure, wished, path }; unsure: on its way, or nobody can say; wished: the person had it so
    readonly property var vpns: [...root.network.ownVpns.filter(v => v.selected).map(v => ({
                key: v.key,
                name: v.name,
                on: v.connected,
                unsure: VPN.status.state === "error",
                wished: !VPN.dropped,
                path: ""
            })), ...root.network.savedVpns.map(p => ({
                key: `saved ${p.uuid}`,
                name: root.nameOf(p),
                on: p.stands,
                unsure: p.active && !p.stands && root.network.vpnBusy !== p.uuid,
                wished: root.network.vpnBusy === p.uuid,
                path: p.path
            }))]
    // By key, of those that stood once: { on, since, told, path, reason }
    property var known: ({})
    // Keys of those that are gone, while it may still be a short gap
    property var gone: []
    // The key that "Connect again" was pressed for
    property string again: ""

    // https://networkmanager.dev/docs/api/latest/nm-dbus-types.html#NMActiveConnectionStateReason
    readonly property int deactivating: 3
    readonly property var reasonsOfAPerson: ["2", "11"]

    function nameOf(profile: var): string {
        return profile.name === "muda-vpn" && root.security.system.everything || profile.name;
    }

    function look(): void {
        const now = Date.now();
        const next = {};
        let gone = root.gone.filter(key => root.vpns.some(v => v.key === key));
        for (const v of root.vpns) {
            const was = root.known[v.key];
            if (v.on) {
                next[v.key] = { on: true, since: was?.on ? was.since : now, told: was?.told ?? false, path: v.path, reason: was?.on && was.path === v.path ? was.reason : "" };
                if (root.again === v.key)
                    root.again = "";
                gone = gone.filter(key => key !== v.key);
                notices.takeBack(v.key);
            } else if (was && v.unsure) {
                next[v.key] = was;
            } else if (was && !v.wished && !root.reasonsOfAPerson.includes(was.reason)) {
                next[v.key] = Object.assign({}, was, { on: false, told: was.told && !(was.on && now - was.since > root.steadyAfter) });
                if (was.on)
                    gone = [...gone, v.key];
            } else {
                gone = gone.filter(key => key !== v.key);
                notices.takeBack(v.key);
            }
        }
        root.known = next;
        const more = gone.some(key => !root.gone.includes(key));
        if (gone.join() !== root.gone.join())
            root.gone = gone;
        if (!more)
            return;
        root.security.refresh();
        if (patience.running)
            patience.restart();
    }

    function meaning(): string {
        if (root.security.system.killswitch && root.security.net.holds === true)
            return Tr.tr("Security blocks everything outside a tunnel, so there may be no internet until it is connected again.");
        const others = root.vpns.filter(v => v.on).map(v => v.name);
        if (others.length > 0)
            return Tr.tr("What went through it takes another way now. Still connected: %1.").arg(others.join(", "));
        return Tr.tr("What went through it now goes out openly, over %1.").arg(root.network.name);
    }

    function tell(vpn: var): void {
        notices.takeBack(vpn.key);
        notices.tell(Tr.tr("The VPN %1 has ended").arg(vpn.name), root.meaning(), "network-vpn", {
            about: vpn.key,
            options: ["-u", "critical"],
            buttons: [["again", Tr.tr("Connect again")]],
            pressed: key => {
                if (key !== "again")
                    return;
                root.again = vpn.key;
                root.network.connectVpn(vpn.key);
            }
        });
    }

    onVpnsChanged: root.look()
    Component.onCompleted: root.look()

    Timer {
        id: patience

        interval: root.gone.some(key => root.known[key]?.told) ? root.shortGapOnceTold : root.shortGap
        running: root.gone.length > 0 && Nmcli.isConnected
        onTriggered: {
            const ended = root.vpns.filter(v => root.gone.includes(v.key));
            root.known = Object.assign({}, root.known, ...ended.map(v => ({ [v.key]: Object.assign({}, root.known[v.key], { told: true }) })));
            root.gone = [];
            ended.forEach(root.tell);
        }
    }

    // The first word of an end has its reason: the last one of a VPN names the user, whoever it was
    // https://github.com/NetworkManager/NetworkManager/blob/main/src/core/vpn/nm-vpn-connection.c, dispatcher_pre_down_done
    Connections {
        target: Nmcli

        function onMoved(what: list<string>): void {
            if (what.length !== 3 || Number(what[1]) < root.deactivating)
                return;
            const key = Object.keys(root.known).find(k => root.known[k].path === what[0]);
            if (!key || root.known[key].reason !== "")
                return;
            root.known = Object.assign({}, root.known, { [key]: Object.assign({}, root.known[key], { reason: what[2] }) });
            root.look();
        }
    }

    Connections {
        target: root.network

        function onVpnFailedChanged(): void {
            if (root.network.vpnFailed === "" || root.again !== `saved ${root.network.vpnFailed}`)
                return;
            const vpn = root.vpns.find(v => v.key === root.again);
            root.again = "";
            if (vpn)
                notices.tell(Tr.tr("VPN connection failed"), Tr.tr("Could not connect to %1").arg(vpn.name), "network-vpn", { about: vpn.key });
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Network")
    }
}
