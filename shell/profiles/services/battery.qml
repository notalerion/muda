// SPDX-License-Identifier: GPL-3.0-or-later
// Charge limit, so that a battery that is always plugged in lasts longer. Off until the user chooses
// one; set again at login and after waking up, because some computers forget it. How: battery.py.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.utils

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
    readonly property int wanted: Number.isInteger(kept.values.limit) && kept.values.limit >= 0 && kept.values.limit <= 100 ? kept.values.limit : -1
    // Charging to 100 % this time
    property bool once: false

    readonly property bool available: root.hasBattery && root.way !== "" && root.way !== "missing"
    readonly property bool limited: root.available && root.limit < 100
    // At the limit: plugged in and not charging is right
    readonly property bool resting: root.limited && root.limit > 0 && root.pluggedIn && root.percent >= root.limit - 1

    readonly property bool loaded: kept.settled

    function refresh(): void {
        if (root.hasBattery)
            root.run(["status"]);
    }

    function setLimit(value: int): void {
        const before = root.wanted;
        root.once = false;
        root.limit = value;
        kept.change({ limit: value });
        root.run(["set", String(value)], () => {
            if (root.wanted === value)
                kept.change({ limit: before });
        });
    }

    function fullOnce(): void {
        if (!root.limited || !root.pluggedIn)
            return;
        // A limit set elsewhere counts as chosen, or it would not come back
        if (root.wanted < 0 || root.wanted === 100) {
            kept.change({ limit: root.limit });
        }
        root.once = true;
        root.run(["full"]);
    }

    // The user's choice again: after login, after waking up, after charging once
    function restore(): void {
        root.once = false;
        if (root.hasBattery && kept.settled)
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

    function run(args: var, failed = null): void {
        helper.call(args, said => {
            root.error = said.error;
            if (said.choices) {
                root.way = said.way;
                root.limit = said.limit;
                root.choices = said.choices;
            }
            if (root.error !== "") {
                console.warn(`Battery limit: ${root.error}`);
                root.once = false;
                failed?.();
            }
        }, null);
    }

    HelperProcess {
        id: helper

        script: "battery.py"
        repeats: true
    }

    Kept {
        id: kept

        name: "battery"
    }
}
