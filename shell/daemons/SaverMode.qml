// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of ReserveMode.qml, which had profile, rate and effects for itself
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Caelestia.State
import qs.services

// Does what the energy saver (services/Saver.qml) saves: the power profile, 60 Hz on the screen of the laptop, no blur
// and no shadows. Each thing is written down before it is changed, so also a shell that starts anew can undo it, and it is
// undone only where it still is as we set it.
Scope {
    id: root

    property bool ready: false

    function follow(): void {
        if (!root.ready)
            return;
        if (Saver.on) {
            if (!Saver.before)
                Saver.save({ before: {} });
            root.setProfile();
            root.calm();
        } else if (Saver.before) {
            root.undo();
        }
    }

    function note(part: var): void {
        Saver.save({ before: Object.assign({}, Saver.before, part) });
    }

    // Once: who chooses another one meanwhile keeps it
    function setProfile(): void {
        if (!Power.hasProfiles || Saver.before.profile !== undefined)
            return;
        root.note({ profile: PowerProfiles.profile });
        PowerProfiles.profile = PowerProfile.PowerSaver;
    }

    // The compositor forgets this when it reads its settings again
    function calm(): void {
        root.reduce("true");
        Hypr.extras.batchRequest(["j/monitors"], said => {
            const m = [...(said ?? [])].find(m => root.isPanel(m.name) && !m.disabled && (m.mirrorOf ?? "none") === "none");
            const rate = Saver.on ? root.slowest(m) : 0;
            if (!rate)
                return;
            root.note({ rate: { name: m.name, size: `${m.width}x${m.height}`, was: m.refreshRate, set: rate } });
            root.setRate(m, rate);
        });
    }

    function undo(): void {
        const before = Saver.before;
        if (before.profile !== undefined && Power.hasProfiles && PowerProfiles.profile === PowerProfile.PowerSaver)
            PowerProfiles.profile = before.profile;
        root.reduce("nil");
        Hypr.extras.batchRequest(["j/monitors"], said => {
            if (Saver.on)
                return;
            const m = [...(said ?? [])].find(m => m.name === before.rate?.name);
            if (m && `${m.width}x${m.height}` === before.rate.size && Math.abs(m.refreshRate - before.rate.set) < 0.5)
                root.setRate(m, before.rate.was);
            // The profile waits for its daemon, which can come later than we do
            Saver.save({ before: before.profile === undefined || Power.hasProfiles ? null : { profile: before.profile } });
        });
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
        refresh.restart();
    }

    // What a version before this one, that ended in the middle, had written down elsewhere
    function takeOver(): void {
        const old = Reserve.before ?? {};
        const profile = old.profile ?? (RuntimeState.profileBeforeSaver >= 0 ? RuntimeState.profileBeforeSaver : undefined);
        RuntimeState.profileBeforeSaver = -1;
        if (!Saver.before && (profile !== undefined || old.rate))
            Saver.save({ before: Object.assign({}, profile !== undefined ? { profile } : {}, old.rate ? { rate: old.rate } : {}) });
    }

    Connections {
        target: Saver

        function onOnChanged(): void {
            Qt.callLater(root.follow);
        }
    }

    Connections {
        target: Power

        function onHasProfilesChanged(): void {
            root.follow();
        }
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            again.restart();
        }
    }

    Connections {
        target: Saver.on ? Hyprland : null

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "monitoradded")
                again.restart();
        }
    }

    // The screens say what they are a moment after the start
    Timer {
        interval: 2500
        running: Saver.settled && Reserve.settled && !root.ready
        onTriggered: {
            root.takeOver();
            root.ready = true;
            root.follow();
        }
    }

    // After displays.qml has put the screens as the user wants them
    Timer {
        id: again

        interval: 2500
        onTriggered: {
            if (Saver.on && root.ready)
                root.calm();
        }
    }

    Timer {
        id: refresh

        interval: 800
        onTriggered: Hyprland.refreshMonitors()
    }
}
