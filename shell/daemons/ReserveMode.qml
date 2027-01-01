// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.services

// The least a computer can do, while it lives from the backup power (services/Reserve.qml), and back. On top of the
// energy saver (SaverMode.qml), which has the power profile, the rate of the screen and the effects.
// Lights of modules/devices, updates and widgets wait by themselves: they are told in profiles/Services.qml.
// No program is stopped or frozen: nobody can know that it has no unsaved text.
Scope {
    id: root

    readonly property bool wanted: Reserve.on
    readonly property string helper: "/usr/local/lib/muda/muda-low"
    readonly property var ways: ({
            bluetooth: { now: () => Bluetooth.defaultAdapter?.enabled, set: on => Bluetooth.defaultAdapter && (Bluetooth.defaultAdapter.enabled = on) },
            wifi: { now: () => false, set: on => Nmcli.enableWifi(on, null) }
        })

    property bool ready: false

    onWantedChanged: Qt.callLater(root.follow)

    function follow(): void {
        if (!root.ready || !root.wanted && Holds.by("reserve").length === 0)
            return;
        Quickshell.execDetached(["sh", "-c", '[ ! -x "$1" ] || exec pkexec "$1" "$2"', "sh", root.helper, root.wanted ? "on" : "off"]);
        if (root.wanted)
            root.save();
        else
            Holds.giveAll("reserve", root.ways);
        lights.running = true;
    }

    // The screens, the lights and Bluetooth say what they are a moment after the start
    Timer {
        interval: 2500
        running: Reserve.settled && Holds.settled && !root.ready
        onTriggered: {
            root.takeFromOlderMuda();
            root.ready = true;
            root.follow();
        }
    }

    function save(): void {
        // Keyboard, mouse and headphones hang on it; also what does not say what it is, and a mouse that sleeps
        const sleeps = d => d.paired && /^input-(mouse|keyboard|tablet)/.test(d.icon) && !LaptopKeys.there;
        const free = Bluetooth.defaultAdapter?.enabled && !Bluetooth.devices.values.some(d => d.connected && !/^(phone|computer)/.test(d.icon) || sleeps(d));
        Holds.hold("reserve", root.ways, free ? { bluetooth: false } : {});
    }

    function takeFromOlderMuda(): void {
        const old = Reserve.stored.before;
        if (old === undefined)
            return;
        if (old) {
            Holds.enter("reserve");
            for (const thing of ["bluetooth", "wifi"].filter(t => old[t]))
                Holds.take("reserve", thing, true, false);
            for (const l of old.lights ?? [])
                Holds.take("reserve", `${l.kind} ${l.name}`, l.was, l.set);
        }
        Reserve.save({ before: undefined });
    }

    Connections {
        target: Reserve

        function onTurnWifiOff(): void {
            if (!root.wanted || !Nmcli.wifiEnabled)
                return;
            Holds.take("reserve", "wifi", true, false);
            Nmcli.enableWifi(false, null);
        }
    }

    // Screen and lights of the keyboard, in the numbers of the kernel, so that they come back exactly
    Process {
        id: lights

        command: ["sh", "-c", 'cd "${MUDA_LIGHTS:-/sys/class}" || exit; for d in backlight/* leds/*kbd_backlight*; do [ -r "$d/brightness" ] && echo "$d $(cat "$d/brightness") $(cat "$d/max_brightness")"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const found = root.parse(text);
                if (root.wanted)
                    return found.forEach(l => root.darken(l));
                found.forEach(l => root.lighten(l));
                Holds.by("reserve").forEach(gone => Holds.give("reserve", gone, undefined));
            }
        }
    }

    function parse(text: string): var {
        return text.trim().split("\n").map(line => /^(\w+)\/(\S+) (\d+) (\d+)$/.exec(line)).filter(Boolean).map(m => ({ thing: `${m[1]} ${m[2]}`, kind: m[1], name: m[2], now: Number(m[3]), max: Number(m[4]) }));
    }

    function darken(l: var): void {
        const low = l.kind === "leds" ? 0 : Math.max(1, Math.round(l.max * Reserve.dim / 100));
        if (l.now <= low || Holds.has("reserve", l.thing))
            return;
        Holds.take("reserve", l.thing, l.now, low);
        root.setLight(l, low);
    }

    // Dimmed further because nobody was there: that comes back to what it was too
    function lighten(l: var): void {
        const value = Holds.give("reserve", l.thing, Math.max(l.now, Holds.setBy("reserve", l.thing) ?? 0));
        if (value !== undefined)
            root.setLight(l, value);
    }

    function setLight(l: var, value: real): void {
        Quickshell.execDetached(["brightnessctl", "-q", "-c", l.kind, "-d", l.name, "set", String(value)]);
        // Brightness.qml only knows what went through it
        const panel = l.kind === "backlight" ? Brightness.panel : null;
        if (panel)
            panel.brightness = value / l.max;
    }
}
