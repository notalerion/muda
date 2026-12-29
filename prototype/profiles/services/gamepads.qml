// SPDX-License-Identifier: GPL-3.0-or-later
// Game controllers and what is pressed on them (gamepads.py). Runs only while a page holds it.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell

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

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (root.holders === 0)
            lister.stop();
        else if (on && root.holders === 1)
            lister.call(["follow"], null, said => {
                if (said.ok)
                    root.pads = said.pads;
            });
    }

    function watch(id: string): void {
        reader.stop();
        root.shown = id;
        root.now = null;
        root.error = "";
        // The one before needs a moment to end
        start.restart();
    }

    function rest(): void {
        start.stop();
        reader.stop();
        root.now = null;
    }

    function shake(id: string): void {
        shaker.call(["rumble", id], said => root.error = said.ok ? "" : said.error, null);
    }

    Timer {
        id: start

        interval: 50
        onTriggered: reader.call(["watch", root.shown], said => {
            if (said.ok === false)
                root.error = said.error;
        }, said => {
            if (said.ok)
                root.now = said;
        })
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
