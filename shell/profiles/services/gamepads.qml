// SPDX-License-Identifier: GPL-3.0-or-later
// Game controllers and what is pressed on them (gamepads.py). Runs only while a page holds it.
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    property var pads: []
    // Which one is shown, and what it says: { left, right, triggers, down }
    property string shown: ""
    property var now: null
    property string error: ""
    readonly property bool shaking: shaker.busy
    readonly property var pad: root.pads.find(p => p.id === root.shown) ?? null
    property int holders: 0
    readonly property var down: root.now?.down ?? []
    readonly property var letters: {
        const makers = {
            playstation: { north: "△", east: "○", south: "✕", west: "□" },
            nintendo: { north: "X", east: "A", south: "B", west: "Y" }
        };
        return makers[root.pad?.make] ?? { north: "Y", east: "B", south: "A", west: "X" };
    }
    readonly property var keys: [
        ...[["l1", "L1"], ["r1", "R1"], ["l2", "L2"], ["r2", "R2"], ["select", Tr.tr("Select")], ["start", Tr.tr("Start")], ["home", Tr.tr("Home")], ["l3", "L3"], ["r3", "R3"]]
            .filter(b => root.pad?.buttons.includes(b[0])).map(b => ({ key: b[0], name: b[1] })),
        ...Array.from({ length: root.pad?.more ?? 0 }, (_, i) => ({ key: `+${i + 1}`, name: String(i + 1) }))
    ]

    onPadsChanged: root.takeFirst()

    function takeFirst(): void {
        if (root.holders > 0 && root.pads.length > 0 && !root.pads.some(p => p.id === root.shown))
            root.watch(root.pads[0].id);
    }

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (root.holders === 0) {
            root.rest();
            lister.stop();
        } else if (on && root.holders === 1) {
            root.shown = "";
            root.takeFirst();
            root.look();
        }
    }

    function look(): void {
        lister.call(["list"], said => {
            if (said.ok && JSON.stringify(said.pads) !== JSON.stringify(root.pads))
                root.pads = said.pads;
        });
    }

    function watch(id: string): void {
        reader.stop();
        root.shown = id;
        root.now = null;
        root.error = "";
        reader.call(["watch", id], said => {
            if (said.ok === false)
                root.error = said.error;
        }, said => {
            if (said.ok)
                root.now = said;
        });
    }

    function rest(): void {
        reader.stop();
        root.now = null;
    }

    function shake(id: string): void {
        shaker.call(["rumble", id], said => root.error = said.ok ? "" : said.error, null);
    }

    PlugWatch {
        kinds: ["input", "power_supply"]
        events: ["add", "remove", "change"]
        running: root.holders > 0
        onChanged: root.look()
    }

    HelperProcess {
        id: lister

        script: "gamepads.py"
    }

    HelperProcess {
        id: reader

        script: "gamepads.py"
    }

    HelperProcess {
        id: shaker

        script: "gamepads.py"
    }
}
