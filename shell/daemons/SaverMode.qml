// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of ReserveMode.qml, which had profile, rate and effects for itself
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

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
            root.reduce("true");
        } else if (Holds.by("saver").length > 0) {
            root.reduce("nil");
            Holds.giveAll("saver", Power.modeWay);
        }
    }

    // Blur and shadows, as the style on now knows them
    function reduce(how: string): void {
        Hypr.extras.message(`eval require("hyprland.decoration").set_reduced_effects(${how})`);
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

        function onHasProfilesChanged(): void {
            Qt.callLater(root.follow);
        }
    }

    Connections {
        target: Hypr

        function onScreensPlaced(): void {
            root.placed = true;
            // The compositor forgets this when it reads its settings again
            if (Saver.on && root.ready)
                root.reduce("true");
        }
    }

    CalmRate {
        ready: root.ready
    }
}
