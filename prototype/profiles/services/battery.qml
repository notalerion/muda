// SPDX-License-Identifier: GPL-3.0-or-later
// Charge limit, so that a battery that is always plugged in lasts longer. Off until the user chooses
// one; set again at login and after waking up, because some computers forget it. How: battery.py.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool hasBattery: false
    property bool pluggedIn: false
    property int percent: 100

    // "upower", the name of a device (modules/devices), "missing" (a program is needed) or "" (this battery cannot)
    property string way: ""
    // What the battery really has: 100 none, 0 one that the system chooses by itself
    property int limit: 100
    property var choices: []
    property string error: ""
    // What the user chose; -1 nothing yet
    property int wanted: -1
    // Charging to 100 % this time
    property bool once: false

    readonly property bool available: root.hasBattery && root.way !== "" && root.way !== "missing"
    readonly property bool limited: root.available && root.limit < 100
    // At the limit: plugged in and not charging is right
    readonly property bool resting: root.limited && root.limit > 0 && root.pluggedIn && root.percent >= root.limit - 1

    property bool loaded: false
    property var queue: []

    function refresh(): void {
        if (root.hasBattery)
            root.run(["status"]);
    }

    function setLimit(value: int): void {
        root.once = false;
        root.wanted = value;
        settings.setText(JSON.stringify({ limit: value }));
        root.run(["set", String(value)]);
    }

    function fullOnce(): void {
        if (!root.limited || !root.pluggedIn)
            return;
        // A limit set elsewhere counts as chosen, or it would not come back
        if (root.wanted < 0 || root.wanted === 100) {
            root.wanted = root.limit;
            settings.setText(JSON.stringify({ limit: root.limit }));
        }
        root.once = true;
        root.run(["full"]);
    }

    // The user's choice again: after login, after waking up, after charging once
    function restore(): void {
        root.once = false;
        if (root.hasBattery && root.loaded)
            root.run(root.wanted >= 0 && root.wanted < 100 ? ["set", String(root.wanted)] : ["status"]);
    }

    function endOnce(): void {
        if (root.once && (!root.pluggedIn || root.percent >= 100))
            root.restore();
    }

    onPluggedInChanged: root.endOnce()
    onPercentChanged: root.endOnce()
    onHasBatteryChanged: root.restore()
    onLoadedChanged: root.restore()

    function run(args: var): void {
        root.queue = [...root.queue, args];
        root.next();
    }

    function next(): void {
        if (helper.running || root.queue.length === 0)
            return;
        const args = root.queue[0];
        root.queue = root.queue.slice(1);
        helper.command = ["python3", Qt.resolvedUrl("battery.py").toString().replace(/^file:\/\//, ""), ...args];
        helper.running = true;
    }

    Process {
        id: helper

        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            try {
                const said = JSON.parse(answer.text);
                root.way = said.way;
                root.limit = said.limit;
                root.choices = said.choices;
                root.error = said.error;
            } catch (e) {
                root.error = String(e);
            }
            if (root.error !== "") {
                console.warn(`Battery limit: ${root.error}`);
                root.once = false;
            }
            root.next();
        }
    }

    FileView {
        id: settings

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/battery.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text()).limit;
                if (Number.isInteger(kept) && kept >= 0 && kept <= 100)
                    root.wanted = kept;
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
