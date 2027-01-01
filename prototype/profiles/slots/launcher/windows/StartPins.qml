// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

QtObject {
    id: root

    required property var services

    readonly property var signs: ({ open: "open", strong: "flash-on", key: "keyboard", properties: "wrench", uninstall: "delete" })
    readonly property var everydayKinds: [
        ["web-browser", ["WebBrowser"]],
        ["files", ["FileManager"]],
        ["settings", []],
        ["terminal", ["TerminalEmulator"]],
        ["text-editor", ["TextEditor"]],
        ["calculator", ["Calculator"]],
        ["photos", ["Graphics", "Viewer"]],
        ["video", ["AudioVideo", "Player"]],
        ["mail", ["Email"]],
        ["calendar", ["Calendar"]],
        ["store", ["PackageManager"]]
    ]

    readonly property var allEntries: root.services.apps.entries.filter(e => !root.isSettingsPage(e)).map(e => ({ entry: e, key: e.name.toLowerCase() })).sort((a, b) => a.key < b.key ? -1 : a.key > b.key ? 1 : a.entry.name.localeCompare(b.entry.name)).map(e => e.entry)

    readonly property var newest: root.services.apps.newest.filter(e => !root.isSettingsPage(e)).slice(0, 6)

    readonly property var everydayEntries: {
        const byUse = root.allEntries.slice().sort((a, b) => b.frequency - a.frequency);
        const everyday = new Set();
        for (const [role, categories] of root.everydayKinds) {
            const found = byUse.find(e => e.role === role || role === "settings" && root.isSettings(e))
                ?? byUse.find(e => categories.length > 0 && categories.every(c => e.categories.includes(c)));
            if (found)
                everyday.add(found);
        }
        return [...new Set([...everyday, ...byUse.filter(e => e.frequency > 0)])].slice(0, 18);
    }

    readonly property var entries: {
        const own = Array.from(root.services.apps.favourites ?? []).map(String).filter(id => id !== "");
        if (own.length === 0)
            return root.everydayEntries;
        const known = new Map(root.services.apps.entries.map(e => [e.id.toLowerCase(), e]));
        return own.map(id => known.get(id.toLowerCase()) ?? { id: id, name: root.services.taskbar.programOf(id, true).name });
    }

    readonly property var pinnedIds: new Set(root.entries.map(e => e.id.toLowerCase()))

    function isSettings(entry: var): bool {
        return entry.role === "settings" || entry.id === "muda-settings";
    }

    function isSettingsPage(entry: var): bool {
        return /^kcm_/.test(entry.id)
            || entry.categories.some(w => /^(DesktopSettings|X-(XFCE|GNOME)-.*Settings.*)$/.test(w))
            && !entry.categories.some(w => /^(System|AudioVideo|Audio)$/.test(w));
    }

    function has(appId: string): bool {
        return root.pinnedIds.has(appId.toLowerCase());
    }

    function toggle(appId: string): void {
        const apps = root.services.apps;
        if ((apps.favourites ?? []).length === 0)
            root.everydayEntries.map(e => e.id).forEach(id => apps.toggleFavourite(id));
        apps.toggleFavourite(appId);
    }

    function menu(appId: string): var {
        const on = root.has(appId);
        const startPin = {
            id: "favourite",
            on: on,
            text: on ? root.services.i18n.tr("Unpin from Start") : root.services.i18n.tr("Pin to Start"),
            run: () => root.toggle(appId)
        };
        return root.services.apps.menu(appId, ["favourite", "bar"]).map(e => e.id === "favourite" ? startPin : e).map(e => ({
            id: e.id,
            text: e.text,
            sign: ["favourite", "bar"].includes(e.id) ? (e.on ? "pin-off" : "pin") : root.signs[e.id] ?? "",
            leaves: Boolean(e.leaves),
            run: e.run
        }));
    }
}
