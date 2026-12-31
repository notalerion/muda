// SPDX-License-Identifier: GPL-3.0-or-later
// Settings > System > Multitasking. hypr/hyprland/snap.lua and desktops.lua read the same file.
import QtQuick
import Quickshell
import qs.utils

QtObject {
    id: root

    readonly property alias defaults: kept.standards
    readonly property Kept file: Kept {
        id: kept

        name: "multitasking"
        standards: ({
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
        onSaved: Quickshell.execDetached(["hyprctl", "eval", 'local ok, s = pcall(require, "hyprland.snap"); if ok and s.read_options then s.read_options() end; local found, d = pcall(require, "hyprland.desktops"); if found then d.read_options() end'])
    }

    function get(key: string): var {
        return kept.values[key];
    }

    function set(key: string, value: var): void {
        if (!(key in root.defaults) || typeof value !== typeof root.defaults[key])
            return;
        kept.change({ [key]: value });
    }
}
