// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

// What is pinned to Start: the user's own choice, and until there is one the everyday apps
QtObject {
    id: root

    required property var services

    readonly property var preparedCatalog: {
        const rev = Number(root.services?.apps?.identityRevision ?? 0);
        void rev;
        const rawList = Array.from(root.services?.apps?.entries ?? []);
        const appsSvc = root.services?.apps ?? null;
        const byLowerId = ({});
        const filtered = [];

        for (let i = 0; i < rawList.length; i++) {
            const e = rawList[i];
            if (!e)
                continue;
            const id = String(e.id ?? "");
            const idLower = id.toLowerCase();
            const rawName = String(e.name ?? "");
            const displayName = Looks.appName(id, rawName);
            const iconSource = String(e.iconPath || (appsSvc?.iconFor ? appsSvc.iconFor(id) : "") || e.icon || id);
            const role = String(e.role ?? (appsSvc?.identity ? appsSvc.identity(id)?.role : "") ?? "");
            const words = Array.from(e.categories ?? []);
            const item = {
                id: id,
                idLower: idLower,
                name: rawName,
                displayName: displayName,
                sortKey: displayName.toLowerCase(),
                icon: String(e.icon ?? ""),
                iconPath: iconSource,
                iconSource: iconSource,
                role: role,
                categories: words,
                frequency: Number(e.frequency ?? 0)
            };
            if (idLower !== "")
                byLowerId[idLower] = item;

            // Settings pages of KDE, XFCE and GNOME are found by searching, as single pages are in Windows
            const isDePage = words.some(w => /^(DesktopSettings|X-(XFCE|GNOME)-.*Settings.*)$/.test(w));
            if (!/^kcm_/.test(id) && !(isDePage && !words.some(w => /^(System|AudioVideo|Audio)$/.test(w))))
                filtered.push(item);
        }

        filtered.sort((a, b) => {
            if (a.sortKey < b.sortKey)
                return -1;
            if (a.sortKey > b.sortKey)
                return 1;
            return a.displayName.localeCompare(b.displayName);
        });

        return {
            filtered: filtered,
            byLowerId: byLowerId
        };
    }

    readonly property var allEntries: root.preparedCatalog.filtered

    // Before the user pins anything: the everyday apps that are installed, in the order of Windows,
    // then the ones opened most. Of several browsers or players, the one opened most
    readonly property var everydayEntries: {
        const byUse = root.allEntries.slice().sort((a, b) => b.frequency - a.frequency);
        // Role of the app map, else all of these freedesktop categories
        const wanted = [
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
            ["software", ["PackageManager"]]
        ];
        const everyday = [];
        for (const [role, categories] of wanted) {
            const found = byUse.find(e => e.role === role || (role === "settings" && e.id === "muda-settings"))
                ?? byUse.find(e => categories.length > 0 && categories.every(c => e.categories.includes(c)));
            if (found && !everyday.includes(found))
                everyday.push(found);
        }
        const used = byUse.filter(e => e.frequency > 0 && !everyday.includes(e));
        return everyday.concat(used).slice(0, 18);
    }

    readonly property var entries: {
        const own = Array.from(root.services?.apps?.favourites ?? []).map(id => String(id ?? "")).filter(id => id !== "");
        if (own.length === 0)
            return root.everydayEntries;
        const byLower = root.preparedCatalog.byLowerId;
        const appsSvc = root.services?.apps ?? null;
        return own.map(id => {
            const hit = byLower[id.toLowerCase()];
            if (hit)
                return hit;
            const fallbackName = StringUtils.toTitleCase(id);
            return {
                id: id,
                idLower: id.toLowerCase(),
                name: fallbackName,
                displayName: Looks.appName(id, fallbackName),
                iconSource: String((appsSvc?.iconFor ? appsSvc.iconFor(id) : "") || id)
            };
        });
    }

    readonly property var pinnedIdMap: {
        const map = ({});
        const list = root.entries;
        for (let i = 0; i < list.length; i++) {
            const key = String(list[i]?.id ?? "").toLowerCase();
            if (key !== "")
                map[key] = true;
        }
        return map;
    }

    readonly property var barPinnedIdMap: {
        const map = ({});
        const list = root.services?.apps?.pinnedBar ?? [];
        for (let i = 0; i < list.length; i++) {
            const key = String(list[i] ?? "");
            if (key !== "")
                map[key] = true;
        }
        return map;
    }

    function has(appId: string): bool {
        return Boolean(root.pinnedIdMap[appId.toLowerCase()]);
    }

    function isBarPinned(appId: string): bool {
        return Boolean(root.barPinnedIdMap[appId]);
    }

    // The first change turns the everyday apps into the user's own list, so that the others stay
    function toggle(appId: string): void {
        if ((root.services.apps.favourites ?? []).length === 0) {
            for (const id of root.everydayEntries.map(e => String(e?.id ?? "")))
                root.services.apps.toggleFavourite(id);
        }
        root.services.apps.toggleFavourite(appId);
    }
}
