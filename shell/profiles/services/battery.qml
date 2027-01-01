// SPDX-License-Identifier: GPL-3.0-or-later
// Charge limit, so that a battery that is always plugged in lasts longer. Off until the user chooses
// one; set again at login and after waking up, because some computers forget it. How: battery.py.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    readonly property bool hasBattery: Power.hasBattery
    readonly property bool pluggedIn: !Power.onBattery
    readonly property int percent: Power.realPercent

    // "upower", the name of a device (modules/devices), "missing" (a program is needed) or "" (this battery cannot)
    property string way: ""
    // What the battery really has: 100 none, 0 one that the system chooses by itself
    property int limit: 100
    property var choices: []
    property string error: ""
    // Google calls a battery below 80 % "Reduced": https://support.google.com/pixelphone/answer/15738128
    readonly property int wornBelow: 80
    // Below 70 % Microsoft offers a new one for its laptops: https://support.microsoft.com/en-us/surface/battery/how-to-check-your-surface-battery-capacity
    readonly property int changeBelow: 70
    // [{ held, cycles }] of battery.py
    property var measured: []
    // One line for each battery whose numbers can be true: { title, meaning, cycles }
    readonly property var ages: root.measured.map((b, i) => ({
                title: root.ageTitle(b.held, root.measured.length > 1 ? i + 1 : 0),
                meaning: root.meaningOf(b.held),
                cycles: b.cycles > 0 ? Tr.tr("%1 full charges").arg(b.cycles) : "",
                known: b.held > 0 || b.cycles > 0
            })).filter(b => b.known)
    // What the user chose; -1 nothing yet
    readonly property int wanted: Number.isInteger(kept.values.limit) && kept.values.limit >= 0 && kept.values.limit <= 100 ? kept.values.limit : -1
    // Charging to 100 % this time
    property bool once: false

    readonly property bool available: root.hasBattery && root.way !== "" && root.way !== "missing"
    readonly property bool limited: root.available && root.limit < 100
    // At the limit: plugged in and not charging is right
    readonly property bool resting: root.limited && root.limit > 0 && root.pluggedIn && root.percent >= root.limit - 1

    readonly property bool loaded: kept.settled

    function ageTitle(held: int, number: int): string {
        if (held <= 0)
            return number > 0 ? Tr.tr("Battery %1").arg(number) : Tr.tr("Battery");
        return number > 0 ? Tr.tr("Battery %1 holds %2% of what it held when new").arg(number).arg(held) : Tr.tr("Holds %1% of what it held when new").arg(held);
    }

    function meaningOf(held: int): string {
        if (held <= 0)
            return "";
        return held >= root.wornBelow ? Tr.tr("Good") : held >= root.changeBelow ? Tr.tr("Worn: a charge lasts shorter than when it was new") : Tr.tr("Very worn: with a new battery it runs clearly longer");
    }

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
            if (said.batteries)
                root.measured = said.batteries;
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
