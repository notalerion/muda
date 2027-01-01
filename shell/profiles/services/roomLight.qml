// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://gitlab.gnome.org/GNOME/gnome-settings-daemon/-/blob/master/plugins/power/gsd-power-manager.c (the hand sets the scale); the waits are those of Android, config_autoBrightness*LightDebounce
// The built-in screen follows the light of the room, once that is switched on; who moves the brightness moves the whole curve
import QtQuick
import Quickshell
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    required property bool lidClosed

    readonly property var monitor: Brightness.panel
    readonly property bool there: sensor.there && root.monitor !== null
    readonly property bool on: choice.values.on
    readonly property bool reads: root.there && root.on && root.monitor.known && Power.screensOn && !Power.dimmed && !SessionManager.locked && !Reserve.on && !root.lidClosed

    // Tenfold light is one step more, as the eye has it; so a sensor that does not count in lux only shifts the curve
    readonly property real noticed: 0.15
    readonly property real darkest: 0.05
    property real light: NaN
    property real settledLight: NaN
    property real target: NaN
    readonly property int left: root.reads && !isNaN(root.target) ? Math.round(root.target * 100) - Math.round(root.monitor.brightness * 100) : 0
    property bool handWaits: false

    function setOn(on: bool): void {
        root.settledLight = NaN;
        root.target = NaN;
        root.handWaits = false;
        choice.change({ on });
    }

    function isHere(screenName: string): bool {
        return root.there && screenName === root.monitor.modelData.name;
    }

    function leads(screenName: string): bool {
        return root.on && screenName === root.monitor?.modelData.name;
    }

    function usual(light: real): real {
        return Math.min(1, 0.08 + 0.27 * light);
    }

    function bend(level: real): void {
        lasting.stop();
        root.settledLight = root.light;
        choice.change({ shift: level - root.usual(root.light) });
    }

    function heard(line: string): void {
        const said = line.match(/(?:Light changed: |sensor \(value: )([\d.]+)/);
        if (!said || !root.reads)
            return;
        if (isNaN(root.light))
            begun.restart();
        root.light = Math.log10(1 + Number(said[1]));
        if (root.handWaits) {
            root.handWaits = false;
            root.bend(root.monitor.brightness);
        } else if (Math.abs(root.light - root.settledLight) <= root.noticed) {
            lasting.stop();
        } else if (!lasting.running) {
            lasting.interval = begun.elapsedMs() < 1000 ? 500 : root.light > root.settledLight ? 4000 : 8000;
            lasting.start();
        }
    }

    onReadsChanged: {
        lasting.stop();
        root.light = NaN;
    }

    ElapsedTimer {
        id: begun
    }

    Timer {
        id: lasting

        onTriggered: {
            root.settledLight = root.light;
            root.target = Math.max(root.darkest, Math.min(1, root.usual(root.light) + choice.values.shift));
        }
    }

    Connections {
        target: root.monitor

        function onChosen(level: real): void {
            root.target = NaN;
            if (!root.on)
                return;
            root.handWaits = isNaN(root.light);
            if (!root.handWaits)
                root.bend(level);
        }
    }

    Sensor {
        id: sensor

        has: "HasAmbientLight"
        option: "--light"
        looked: root.monitor !== null
        reads: root.reads
        onHeard: line => root.heard(line)
    }

    Kept {
        id: choice

        name: "room-light"
        standards: ({ on: false, shift: 0 })
    }
}
