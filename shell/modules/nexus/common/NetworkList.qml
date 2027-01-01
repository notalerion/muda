// SPDX-License-Identifier: GPL-3.0-or-later
// The Wi-Fi networks near, as rows for a Group: a press connects, the one in use opens its page
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.nexus
import qs.utils

Repeater {
    id: root

    required property NexusState nState
    required property var net
    property var shown: root.net?.networks ?? []
    property string asking: ""

    function press(n: var): void {
        if (n.active) {
            root.nState.openNetwork(n.ssid, "");
            return;
        }
        root.net.clearError();
        if (n.needsKey)
            root.asking = root.asking === n.ssid ? "" : n.ssid;
        else
            root.net.connect(n.ssid, "");
    }

    function stateText(n: var): string {
        return root.net.repairOf(n.ssid, n.active) || (n.connecting ? Tr.tr("Connecting...") : n.active ? Tr.trCtx("Connected", "network connected") : n.refusedText || (n.known ? Tr.trCtx("Saved", "network saved") : ""));
    }

    function takeWanted(): void {
        const ssid = root.net?.wantedSsid ?? "";
        if (root.shown.some(n => n.ssid === ssid) && root.net.takeWanted(ssid))
            root.asking = ssid;
    }

    onShownChanged: Qt.callLater(root.takeWanted)
    Component.onCompleted: Qt.callLater(root.takeWanted)

    readonly property Connections answers: Connections {
        target: root.net

        function onWantedSsidChanged(): void {
            root.takeWanted();
        }

        function onConnectErrorSsidChanged(): void {
            if (root.net.connectErrorSsid !== "" && root.net.connectErrorKind === "password")
                root.asking = root.net.connectErrorSsid;
        }

        function onSsidChanged(): void {
            if (root.net.ssid === root.asking)
                root.asking = "";
        }
    }

    // By name: what is typed for one stays while the others change their places
    model: ScriptModel {
        values: root.shown.map(n => n.ssid)
    }

    delegate: FoldRow {
        id: entry

        required property string modelData
        readonly property var n: root.net?.networks.find(n => n.ssid === entry.modelData) ?? ({})
        readonly property string error: root.net?.connectErrorSsid === entry.modelData ? root.net.connectError : ""
        readonly property int shortest: entry.n.shortestKey ?? 8

        icon: Icons.getNetworkIcon(entry.n.strength ?? 0)
        text: entry.modelData
        subtext: entry.error || root.stateText(entry.n)
        value: `${entry.n.security || Tr.trCtx("Open", "wifi security type")}  ${entry.n.strength ?? 0} %`
        bad: entry.error !== ""
        trailingIcon: entry.n.active ? "settings" : entry.n.secured ? "lock" : ""
        open: root.asking === entry.modelData && !entry.n.connecting && !entry.n.active
        acts: entry.bad
        actions: [
            ...(entry.bad && root.net.connectFix !== "" ? [{ icon: "build", text: root.net.connectFix, run: () => root.net.fixConnect() }] : []),
            ...(entry.n.active ? [{ icon: "link_off", text: Tr.tr("Disconnect"), run: () => root.net.disconnect() }] : [])
        ]
        onClicked: {
            if (!entry.n.connecting)
                root.press(entry.n);
        }

        TextFieldRow {
            id: key

            label: Tr.tr("Password, then Enter")
            secret: true
            validate: words => words === "" || words.length >= entry.shortest
            errorText: Tr.tr("Password must be at least 8 characters")
            onAccepted: words => {
                if (words.length < entry.shortest)
                    return;
                key.clear();
                root.net.connect(entry.modelData, words);
            }
            Component.onCompleted: key.takeKeys()
        }
    }
}
