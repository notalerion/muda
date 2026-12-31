// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Caelestia.I18n
import qs.services

// The least a computer can do, while it lives from the backup power (services/Reserve.qml), and back. On top of the
// energy saver (SaverMode.qml), which has the power profile, the rate of the screen and the effects.
// Each thing is written down before it is changed, so also a shell that starts anew can undo it. It is
// undone only where it still is as we set it: what the user changed meanwhile stays.
// Lights of modules/devices, updates and widgets wait by themselves: they are told in profiles/Services.qml.
// No program is stopped or frozen: nobody can know that it has no unsaved text.
Scope {
    id: root

    readonly property bool wanted: Reserve.on
    readonly property int dim: 15 // percent
    readonly property string helper: "/usr/local/lib/muda/muda-low"

    property bool ready: false

    onWantedChanged: Qt.callLater(root.follow)

    function follow(): void {
        if (!root.ready)
            return;
        if (root.wanted)
            root.save();
        else if (Reserve.before)
            root.undo();
    }

    // The screens, the lights and Bluetooth say what they are a moment after the start
    Timer {
        interval: 2500
        running: Reserve.settled && !root.ready
        onTriggered: {
            root.ready = true;
            root.follow();
        }
    }

    function note(part: var): void {
        Reserve.save({ before: Object.assign({}, Reserve.before, part) });
    }

    function save(): void {
        if (!Reserve.before)
            root.note({});
        Quickshell.execDetached(["sh", "-c", '[ ! -x "$1" ] || exec pkexec "$1" on', "sh", root.helper]);

        // Keyboard, mouse and headphones hang on it; also what does not say what it is
        const adapter = Bluetooth.defaultAdapter;
        if (adapter?.enabled && !Bluetooth.devices.values.some(d => d.connected && !/^(phone|computer)/.test(d.icon))) {
            root.note({ bluetooth: true });
            adapter.enabled = false;
        }

        lights.look();
        root.tell();
    }

    function isPanel(name: string): bool {
        return /^(eDP|LVDS|DSI)/.test(name);
    }

    function undo(): void {
        const before = Reserve.before;
        Quickshell.execDetached(["sh", "-c", '[ ! -x "$1" ] || exec pkexec "$1" off', "sh", root.helper]);

        if (before.bluetooth && Bluetooth.defaultAdapter)
            Bluetooth.defaultAdapter.enabled = true;
        if (before.wifi)
            Nmcli.enableWifi(true, null);
        lights.restore(before.lights ?? []);

        // Everything is back: from here a new start has nothing to undo
        Reserve.save({ before: null });
        Reserve.saving = [];
        Reserve.wifiOff = false;
    }

    // For the small panel
    function tell(): void {
        const before = Reserve.before ?? {};
        const out = [];
        if (before.lights?.some(l => l.kind === "backlight"))
            out.push(Tr.tr("Screen at %1%").arg(root.dim));
        if (Saver.before?.rate)
            out.push(Tr.tr("%1 Hz").arg(Math.round(Saver.before.rate.set)));
        if (before.lights?.some(l => l.kind === "leds"))
            out.push(Tr.tr("Keyboard light off"));
        if (Power.hasProfiles)
            out.push(Tr.tr("Processor at its lowest"));
        if (before.bluetooth)
            out.push(Tr.tr("Bluetooth off"));
        if (before.wifi)
            out.push(Tr.tr("Wi-Fi off"));
        out.push(Tr.tr("Effects off"), Tr.tr("Updates and backups wait"));
        Reserve.saving = out;
        Reserve.wifiOff = Boolean(before.wifi);
    }

    Connections {
        target: Reserve

        function onTurnWifiOff(): void {
            if (!root.wanted || !Nmcli.wifiEnabled)
                return;
            root.note({ wifi: true });
            Nmcli.enableWifi(false, null);
            root.tell();
        }
    }

    Connections {
        target: Saver

        function onBeforeChanged(): void {
            if (root.wanted && root.ready)
                root.tell();
        }
    }

    // Screen and lights of the keyboard, in the numbers of the kernel, so that they come back exactly
    Process {
        id: lights

        function look(): void {
            lights.running = true;
        }

        function set(kind: string, name: string, value: real): void {
            Quickshell.execDetached(["brightnessctl", "-q", "-c", kind, "-d", name, "set", String(value)]);
        }

        // Brightness.qml only knows what went through it
        function say(part: real): void {
            const panel = Brightness.monitors.find(m => root.isPanel(m.modelData.name));
            if (panel)
                panel.brightness = part;
        }

        function restore(list: var): void {
            restorer.list = list;
            if (list.length > 0)
                restorer.running = true;
        }

        command: ["sh", "-c", root.lister]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.wanted)
                    return;
                const known = Reserve.before?.lights ?? [];
                const list = [...known];
                for (const l of root.parse(text)) {
                    if (known.some(k => k.kind === l.kind && k.name === l.name))
                        continue;
                    const set = l.kind === "leds" ? 0 : Math.max(1, Math.round(l.max * root.dim / 100));
                    if (l.now > set)
                        list.push({ kind: l.kind, name: l.name, was: l.now, set, max: l.max });
                }
                root.note({ lights: list });
                for (const l of list.filter(l => !known.includes(l))) {
                    lights.set(l.kind, l.name, l.set);
                    if (l.kind === "backlight")
                        lights.say(l.set / l.max);
                }
                root.tell();
            }
        }
    }

    readonly property string lister: 'cd "${MUDA_LIGHTS:-/sys/class}" || exit; for d in backlight/* leds/*kbd_backlight*; do [ -r "$d/brightness" ] && echo "$d $(cat "$d/brightness") $(cat "$d/max_brightness")"; done'

    function parse(text: string): var {
        return text.trim().split("\n").map(line => /^(\w+)\/(\S+) (\d+) (\d+)$/.exec(line)).filter(Boolean).map(m => ({ kind: m[1], name: m[2], now: Number(m[3]), max: Number(m[4]) }));
    }

    Process {
        id: restorer

        property var list: []

        command: ["sh", "-c", root.lister]
        stdout: StdioCollector {
            onStreamFinished: {
                const now = root.parse(text);
                for (const l of restorer.list) {
                    const here = now.find(n => n.kind === l.kind && n.name === l.name);
                    // Dimmed further because nobody was there: that comes back to what it was too
                    if (!here || here.now > l.set)
                        continue;
                    lights.set(l.kind, l.name, l.was);
                    if (l.kind === "backlight")
                        lights.say(l.was / l.max);
                }
            }
        }
    }
}
