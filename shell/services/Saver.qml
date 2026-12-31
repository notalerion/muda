pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Reserve.qml beside this and at the energy saver of Windows (goes by the battery level, ends at the charger)

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Caelestia.Config
import qs.services
import qs.utils

// The energy saver, one state for everybody. By itself below N % (Power.saverBelow, 100: as soon as the charger is out),
// or by hand, on the charger too. The charger ends it. What is saved: daemons/SaverMode.qml, Animations.qml, and who reads
// `on`. The backup power (Reserve.qml) stands on top of it.
Singleton {
    id: root

    readonly property bool available: Power.hasBattery || Power.hasProfiles
    readonly property bool on: root.stored.on === true || Reserve.on
    // Every animation takes this many times its length
    readonly property real motion: Reserve.on ? 0 : GlobalConfig.appearance.anim.durations.scale * (root.on ? 0.5 : 1)
    // How everything was before; only SaverMode writes it
    readonly property var before: root.stored.before ?? null

    readonly property string source: !Power.onBattery ? "charger" : Power.saverBelow > 0 && Power.percent <= Power.saverBelow ? "low" : "battery"
    readonly property string lastSource: root.stored.source ?? "charger"

    property var stored: ({})
    property bool settled: false

    function set(on: bool): void {
        root.save({ on });
    }

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    function take(): void {
        if (root.settled)
            return;
        try {
            const read = JSON.parse(file.text() || "{}");
            if (read && typeof read === "object")
                root.stored = read;
        } catch (e) {
            console.warn(`saver.json: ${e}`);
        }
        root.settled = true;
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

    FileView {
        id: file

        path: `${Paths.state}/saver.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: Qt.callLater(root.take)
        onLoadFailed: Qt.callLater(root.take)
    }
}
