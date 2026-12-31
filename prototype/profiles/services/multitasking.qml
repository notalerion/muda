// SPDX-License-Identifier: GPL-3.0-or-later
// Settings > System > Multitasking. hypr/hyprland/snap.lua and desktops.lua read the same file.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property var stored: ({})
    readonly property var defaults: ({
            snap: true,
            snapTop: true, // dragged to the top: maximize
            snapLayouts: true, // Super+Z
            snapBar: true, // the layouts, when a window is dragged to the top
            snapResize: true, // the neighbour follows
            snapAssist: true, // the free part offers the other windows
            taskbarWindows: "all", // or "current": only the desktop in use
            altTabWindows: "all",
            numbers: "apps", // Win + number: a program of the taskbar, or "desktops" (windows style)
            desktops: "separate", // or linked, shared, main: see hypr/hyprland/desktops.lua
            taskViewScreens: "current" // or "all"
        })

    function get(key: string): var {
        const value = root.stored[key];
        return typeof value === typeof root.defaults[key] ? value : root.defaults[key];
    }

    function set(key: string, value: var): void {
        if (!(key in root.defaults) || typeof value !== typeof root.defaults[key])
            return;
        root.stored = Object.assign({}, root.stored, { [key]: value });
        root.file.setText(JSON.stringify(root.stored));
    }

    readonly property FileView file: FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/multitasking.json`
        atomicWrites: true
        watchChanges: true // more than one page of settings can write it
        onFileChanged: reload()
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object" && !Array.isArray(read))
                    root.stored = read;
            } catch (e) {}
        }
        onSaved: Quickshell.execDetached(["hyprctl", "eval", 'local ok, s = pcall(require, "hyprland.snap"); if ok and s.read_options then s.read_options() end; local found, d = pcall(require, "hyprland.desktops"); if found then d.read_options() end'])
    }
}
