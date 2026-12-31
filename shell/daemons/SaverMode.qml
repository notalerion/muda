// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of ReserveMode.qml, which had profile, rate and effects for itself
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

// Does what the energy saver (services/Saver.qml) saves: the power profile, 60 Hz on the screen of the laptop, no blur
// and no shadows.
Scope {
    id: root

    property bool ready: false
    property bool placed: false
    readonly property bool canStart: root.placed && Saver.settled && Reserve.settled && Holds.settled

    onCanStartChanged: {
        if (!root.canStart || root.ready)
            return;
        root.takeFromOlderMuda();
        root.ready = true;
        root.follow();
    }

    function follow(): void {
        if (!root.ready)
            return;
        if (Saver.on) {
            const askedBefore = Holds.has("saver", "mode");
            Holds.hold("saver", Power.modeWay, askedBefore ? {} : { mode: "power-saver" });
            root.calm();
        } else if (Holds.by("saver").length > 0) {
            root.undo();
        }
    }

    // The compositor forgets this when it reads its settings again
    function calm(): void {
        root.reduce("true");
        Hypr.extras.batchRequest(["j/monitors"], said => {
            const m = [...(said ?? [])].find(m => root.isPanel(m.name) && !m.disabled && (m.mirrorOf ?? "none") === "none");
            const rate = Saver.on ? root.slowest(m) : 0;
            if (!rate)
                return;
            Holds.take("saver", root.rateOf(m), m.refreshRate, rate);
            root.setRate(m, rate);
        });
    }

    function undo(): void {
        root.reduce("nil");
        Hypr.extras.batchRequest(["j/monitors"], said => {
            if (Saver.on)
                return;
            const screens = [...(said ?? [])];
            const rates = Holds.by("saver").filter(t => t.startsWith("rate ")).map(thing => {
                const m = screens.find(m => root.rateOf(m) === thing);
                return { [thing]: { now: () => m?.refreshRate, set: rate => m && root.setRate(m, rate) } };
            });
            Holds.giveAll("saver", Object.assign({}, Power.modeWay, ...rates));
        });
    }

    function rateOf(m: var): string {
        return `rate ${m.name} ${m.width}x${m.height}`;
    }

    // Blur and shadows, as the style on now knows them
    function reduce(how: string): void {
        Hypr.extras.message(`eval require("hyprland.decoration").set_reduced_effects(${how})`);
    }

    function isPanel(name: string): bool {
        return /^(eDP|LVDS|DSI)/.test(name);
    }

    // The rate nearest to 60 Hz of the same size, when that is less than now
    function slowest(m: var): real {
        const rates = [...(m?.availableModes ?? [])].map(t => /^(\d+)x(\d+)@([\d.]+)/.exec(t)).filter(r => r && Number(r[1]) === m.width && Number(r[2]) === m.height && Number(r[3]) >= 47).map(r => Number(r[3]));
        rates.sort((a, b) => Math.abs(a - 60) - Math.abs(b - 60));
        return rates.length > 0 && rates[0] < m.refreshRate - 1 ? rates[0] : 0;
    }

    function setRate(m: var, rate: real): void {
        Hypr.extras.message(`eval hl.monitor({ output = ${Hypr.luaString(m.name)}, mode = ${Hypr.luaString(`${m.width}x${m.height}@${Number(rate).toFixed(3)}`)}, position = ${Hypr.luaString(`${m.x}x${m.y}`)}, scale = ${m.scale}, transform = ${m.transform} })`);
        Hypr.roomChanged();
    }

    function takeFromOlderMuda(): void {
        const old = Saver.stored.before;
        if (old === undefined)
            return;
        if (old) {
            Holds.enter("saver");
            if (old.profile !== undefined)
                Holds.take("saver", "mode", Power.modeOf(old.profile), "power-saver");
            if (old.rate)
                Holds.take("saver", `rate ${old.rate.name} ${old.rate.size}`, old.rate.was, old.rate.set);
        }
        Saver.save({ before: undefined });
    }

    Connections {
        target: Saver

        function onOnChanged(): void {
            Qt.callLater(root.follow);
        }
    }

    Connections {
        target: Power

        function onHasModesChanged(): void {
            root.follow();
        }
    }

    Connections {
        target: Hypr

        function onScreensPlaced(): void {
            root.placed = true;
            if (Saver.on && root.ready)
                root.calm();
        }
    }
}
