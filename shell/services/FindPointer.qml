// SPDX-License-Identifier: GPL-3.0-or-later
// "Where is the pointer" as the pages see it; hypr/hyprland/find_pointer.lua hears the key and reads the same file at login.
// From: ScreenKeys.qml
pragma Singleton

import QtQuick
import Quickshell
import qs.utils

Singleton {
    id: root

    readonly property bool on: Boolean(kept.values.on)

    signal found(screenName: string, x: real, y: real)

    function setOn(on: bool): void {
        kept.change({ on: on });
        Hypr.extras.message(`eval require("hyprland.find_pointer").set(${on})`);
    }

    Kept {
        id: kept

        name: "find-pointer"
        standards: ({ on: false })
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic !== "findPointer")
                return;
            const [screenName, x, y] = text.split(",");
            root.found(screenName, Number(x), Number(y));
        }
    }
}
