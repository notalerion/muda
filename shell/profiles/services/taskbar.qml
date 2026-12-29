// SPDX-License-Identifier: GPL-3.0-or-later
// What the user chose for the taskbar (Settings > Personalization > Taskbar). Services.qml keeps it on disk.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell

QtObject {
    id: root

    // Only what differs from the defaults below
    property var stored: ({})
    // The order of the buttons after dragging, for this session. The pinned apps keep theirs on disk
    property var order: []

    readonly property var defaults: ({
            alignment: "center", // or "left"
            search: false, // you search by typing in Start
            taskView: true,
            widgets: true,
            allScreens: true,
            appsOn: "main", // "all", "main" (and where the window is open) or "open"
            mainScreen: "",
            combine: "always", // "full" or "never"
            combineOther: "always",
            autoHide: false,
            badges: true,
            seconds: false,
            corner: true,
            clipboard: true // the clipboard button, in every style
        })

    // The tray and all apps are on the main screen: the chosen one, else the first
    // landscape one from the top left
    readonly property string mainScreen: {
        const all = [...Quickshell.screens];
        const wanted = root.get("mainScreen");
        if (all.some(s => s.name === wanted))
            return wanted;
        const rank = s => (s.width < s.height ? 1e7 : 0) + Math.abs(s.x) + Math.abs(s.y);
        all.sort((a, b) => rank(a) - rank(b));
        return all[0]?.name ?? "";
    }

    signal changed

    function get(key: string): var {
        const value = root.stored[key];
        return typeof value === typeof root.defaults[key] ? value : root.defaults[key];
    }

    function set(key: string, value: var): void {
        if (!(key in root.defaults) || typeof value !== typeof root.defaults[key])
            return;
        const next = Object.assign({}, root.stored);
        if (value === root.defaults[key])
            delete next[key];
        else
            next[key] = value;
        root.stored = next;
        root.changed();
    }

    function restore(value: var): void {
        root.stored = value && typeof value === "object" && !Array.isArray(value) ? value : ({});
    }
}
