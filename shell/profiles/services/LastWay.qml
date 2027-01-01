// SPDX-License-Identifier: GPL-3.0-or-later
// New: the touch screen in inputs.qml and ScreenCheck.qml beside it ask the same way; no desktop looked at asks before its only mouse goes
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    required property var bluetooth
    required property var network
    // { address: "mouse", "keyboard" or "both" }; empty as soon as something else is here to press with
    required property var hanging

    // { what: "radio", "airplane", "disconnect" or "forget", id, kind, screen }, null when nothing is asked
    property var asked: null
    // Seconds left to say "Keep"; 0: nothing is switched off yet
    property alias left: check.left
    readonly property string asking: root.asked && root.left === 0 ? root.asked.what : ""
    readonly property string doing: root.asked?.what ?? ""

    readonly property var ways: ({
            radio: {
                anyway: Tr.tr("Switch off anyway"), keep: Tr.tr("Keep Bluetooth off?"), yes: Tr.tr("Keep"),
                go: () => root.bluetooth.switchRadio(false),
                back: () => root.bluetooth.switchRadio(true)
            },
            airplane: {
                anyway: Tr.tr("Switch off anyway"), keep: Tr.tr("Keep airplane mode on?"), yes: Tr.tr("Keep"),
                go: () => root.network.switchAirplane(true),
                back: () => {
                    root.network.switchAirplane(false);
                    root.bluetooth.switchRadio(true);
                }
            },
            disconnect: {
                anyway: Tr.tr("Disconnect anyway"), keep: Tr.tr("Keep it disconnected?"), yes: Tr.tr("Keep"),
                go: id => root.bluetooth.disconnectDevice(id),
                back: id => root.bluetooth.connectDevice(id)
            },
            forget: {
                anyway: Tr.tr("Forget anyway"), keep: Tr.tr("Forget this device?"), yes: Tr.tr("Forget"),
                go: id => root.bluetooth.disconnectDevice(id),
                back: id => root.bluetooth.connectDevice(id),
                end: id => root.bluetooth.forgetDevice(id)
            }
        })
    readonly property var way: root.ways[root.asked?.what] ?? null

    function stops(what: string, id: string): bool {
        const gone = Object.keys(root.hanging).filter(address => root.bluetooth.device(address)?.connected);
        if (gone.length === 0 || id !== "" && (gone.length > 1 || gone[0] !== id.toUpperCase()))
            return false;
        const kinds = gone.map(address => root.hanging[address]);
        root.left = 0;
        root.asked = { what, id, kind: kinds.every(k => k === kinds[0]) ? kinds[0] : "both", screen: Hypr.focusedMonitor?.name ?? "" };
        return true;
    }

    function take(): void {
        const { asked, way } = root;
        if (root.left === 0) {
            if (asked.id === "")
                trial.put({ what: asked.what });
            way.go(asked.id);
            root.left = 15;
            return;
        }
        root.end();
        way.end?.(asked.id);
    }

    function drop(): void {
        const { asked, way, left } = root;
        root.end();
        if (left > 0)
            way.back(asked.id);
    }

    function end(): void {
        root.asked = null;
        root.left = 0;
        if (trial.stored.what)
            trial.put({});
    }

    readonly property bool radioOn: root.bluetooth.adapter?.enabled ?? false
    onRadioOnChanged: {
        if (root.radioOn && root.left > 0 && root.asked.id === "")
            root.end();
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked && root.asking !== "")
                root.drop();
        }
    }

    Kept {
        id: trial

        name: "bluetooth-trial"
        folder: Paths.state
    }

    readonly property bool unanswered: trial.settled && Boolean(trial.stored.what) && root.asked === null && root.bluetooth.available
    onUnansweredChanged: {
        if (root.unanswered)
            Qt.callLater(root.undoUnanswered);
    }

    function undoUnanswered(): void {
        if (!root.unanswered)
            return;
        const way = root.ways[trial.stored.what];
        root.end();
        way?.back("");
    }

    ScreenCheck {
        id: check

        readonly property bool first: root.left === 0

        where: !root.asked ? "" : root.asked.screen || (Quickshell.screens[0]?.name ?? "")
        question: !first ? root.way?.keep ?? "" : root.asked?.kind === "both" ? Tr.tr("Your mouse and keyboard use Bluetooth") : root.asked?.kind === "mouse" ? Tr.tr("Your mouse uses Bluetooth") : Tr.tr("Your keyboard uses Bluetooth")
        words: first ? Tr.tr("There is no other mouse or keyboard here to undo this with.") : `${Tr.tr("Answer with another mouse or keyboard.")} ${Tr.trN("Back to before in %n second", "Back to before in %n seconds", root.left)}`
        keepText: first ? root.way?.anyway ?? "" : root.way?.yes ?? ""
        backText: first ? Tr.tr("Cancel") : Tr.tr("Back")
        backFirst: first
        onKept: root.take()
        onDropped: root.drop()
    }
}
