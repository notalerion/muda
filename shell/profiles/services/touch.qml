// SPDX-License-Identifier: GPL-3.0-or-later
// Swipes with 3 and 4 fingers and hot corners. hypr/hyprland/touch.lua does what is chosen here;
// shell/modules/corners has the corners.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    property var stored: ({})
    // { "3up": id, "3down", "4up", "4down" }; a missing one is as the desktop ships it
    readonly property var swipes: root.stored.swipes ?? {}
    // { topleft, topright, bottomleft, bottomright: id }
    readonly property var corners: root.stored.corners ?? {}
    // Milliseconds the mouse has to stay in the corner
    readonly property int wait: root.stored.wait ?? 300

    // The names are translated by who shows them
    readonly property var actions: [
        { id: "none", name: "Nothing" },
        { id: "taskview", name: "Task view" },
        { id: "desktop", name: "Show the desktop" },
        { id: "open.start", name: "Start" },
        { id: "quick", name: "Quick settings" },
        { id: "open.notifications", name: "Notifications" },
        { id: "widgets", name: "Widgets" },
        { id: "games", name: "Games" },
        { id: "maximise", name: "Maximise the window" },
        { id: "minimise", name: "Minimise the window" },
        { id: "close", name: "Close the window" },
        { id: "screenshot.region", name: "Screenshot" },
        { id: "media.toggle", name: "Play or pause" },
        { id: "volume.mute", name: "Sound on or off" },
        { id: "open.files", name: "Files" },
        { id: "open.terminal", name: "Terminal" },
        { id: "lock", name: "Lock" },
        { id: "sleep", name: "Sleep" }
    ]

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    function setSwipe(name: string, id: string): void {
        root.save({ swipes: Object.assign({}, root.swipes, { [name]: id }) });
        Quickshell.execDetached(["hyprctl", "eval", 'require("hyprland.touch").apply()']);
    }

    function setCorner(name: string, id: string): void {
        root.save({ corners: Object.assign({}, root.corners, { [name]: id }) });
    }

    function run(id: string): void {
        if (root.actions.some(a => a.id === id))
            Quickshell.execDetached(["hyprctl", "eval", `require("hyprland.touch").run("${id}")`]);
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/touch.json`
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object")
                    root.stored = read;
            } catch (e) {}
        }
    }
}
