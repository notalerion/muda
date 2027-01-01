pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Reserve.qml beside this and at the energy saver of Windows (goes by the battery level, ends at the charger)

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Caelestia.Config
import qs.services
import qs.utils

// The energy saver, one state for everybody. By itself below N % (Power.saverBelow, 100: as soon as the charger is out),
// or by hand, on the charger too. The charger ends it. What is saved: daemons/SaverMode.qml, Animations.qml, and who reads
// `on`. The backup power (Reserve.qml) stands on top of it.
Singleton {
    id: root

    readonly property bool available: Power.hasBattery || Power.daemonRuns
    readonly property bool on: root.stored.on === true || Reserve.on
    readonly property real pace: Reserve.on ? 0 : root.on ? 0.5 : 1
    // Every animation takes this many times its length
    readonly property real motion: GlobalConfig.appearance.anim.durations.scale * root.pace
    // { name, size, was, set } of the screen whose rate is held, by the saver or on battery (ChargerSide.qml), else null
    readonly property var slowed: {
        const thing = Object.keys(Holds.things).find(t => t.startsWith("rate "));
        const [, name, size] = thing?.split(" ") ?? [];
        const held = Holds.things[thing];
        return held ? { name, size, was: held.was, set: held.by[held.by.length - 1].set } : null;
    }

    readonly property string source: !Charge.falling ? "charger" : Power.saverBelow > 0 && Power.batteryPercent <= Power.saverBelow ? "low" : "battery"
    readonly property string lastSource: root.stored.source ?? "charger"

    readonly property alias stored: kept.stored
    readonly property bool settled: kept.settled

    function set(on: bool): void {
        root.save({ on });
    }

    function save(part: var): void {
        kept.change(part);
    }

    // Only a change counts, so what was chosen by hand stays; a loose plug changes nothing
    Timer {
        interval: 5000
        running: root.settled && (UPower.displayDevice.ready || !Power.hasBattery) && root.source !== root.lastSource
        onTriggered: {
            const ends = root.source === "charger" || root.lastSource === "low";
            root.save(Object.assign({ source: root.source }, root.source === "low" ? { on: true } : ends ? { on: false } : {}));
        }
    }

    Kept {
        id: kept

        name: "saver"
        folder: Paths.state
    }
}
