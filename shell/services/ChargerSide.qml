// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at powerdevil (a level for each profile, set, not learned) and gsd-power-manager.c (dims by a fixed part on battery)
pragma Singleton

import QtQuick
import Quickshell
import qs.services
import qs.utils

Singleton {
    id: root

    // "" as long as it is not known, and always without a battery
    readonly property string side: !kept.settled || !Power.hasBattery || !Reserve.sure ? "" : Power.onBattery ? "battery" : "charger"
    readonly property bool remembers: kept.values.brightness
    readonly property bool slower: kept.values.slower
    readonly property bool slow: root.slower && root.side === "battery"
    // The side whose level the screen has; "" while it is on its way
    readonly property string reached: kept.values.reached

    function levelOf(side: string): real {
        const level = kept.values.levels[side];
        return typeof level === "number" ? level : NaN;
    }

    function setRemembers(on: bool): void {
        kept.change({ brightness: on, reached: root.side });
    }

    function setSlower(on: bool): void {
        kept.change({ slower: on });
    }

    function reach(side: string): void {
        if (root.reached !== side)
            kept.change({ reached: side });
    }

    function keepLevel(level: real): void {
        kept.change({ levels: Object.assign({}, kept.values.levels, { [root.side]: level }), reached: root.side });
    }

    Kept {
        id: kept

        name: "charger-side"
        folder: Paths.state
        standards: ({ brightness: false, slower: false, reached: "", levels: {} })
    }
}
