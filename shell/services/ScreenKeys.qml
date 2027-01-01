// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at OnScreenKeyboard.qml of end4, whose state is spread over its config and globals
pragma Singleton

import QtQuick
import Quickshell
import qs.utils

Singleton {
    id: root

    readonly property bool on: Boolean(kept.values.on)
    readonly property bool open: root.on && root.wanted
    property bool partMissing: false
    property var window: null

    property bool wanted: false
    property bool cameByItself: false

    function heightOn(screenName: string): real {
        return root.window?.screen?.name === screenName ? root.window.implicitHeight : 0;
    }

    function setOn(on: bool): void {
        root.partMissing = false;
        root.wanted = false;
        kept.change({ on: on });
    }

    function show(on: bool): void {
        root.cameByItself = false;
        root.wanted = on;
    }

    function toggle(): void {
        const next = !root.open;
        if (!root.on)
            root.setOn(true);
        root.show(next);
    }

    function fieldTouched(active: bool): void {
        if (active === root.wanted || (!active && !root.cameByItself))
            return;
        root.cameByItself = active;
        root.wanted = active;
    }

    Kept {
        id: kept

        name: "screen-keyboard"
        standards: ({ on: false })
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "screenKeyboard")
                root.toggle();
        }
    }
}
