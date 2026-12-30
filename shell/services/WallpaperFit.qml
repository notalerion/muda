// SPDX-License-Identifier: GPL-3.0-or-later
// Which part of a picture a screen shows: x, y, zoom and aspect for each screen and picture. x and y go from 0 (left, top)
// to 1; without an entry the middle is shown. The aspect is kept so that a film needs not be read first.
// (no curly bracket above the pragma: Quickshell stops looking for it there)
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property var all: {
        try {
            return JSON.parse(store.text() || "{}") ?? {};
        } catch (e) {
            return {};
        }
    }

    // The day and the night of one wallpaper (DayNight) share their place
    function key(screen: string, path: string): string {
        return `${screen}|${path.replace(/-sun-(day|dusk|night|special)((-tall)?\.\w+)$/, "-sun$2")}`;
    }

    function read(screen: string, path: string): var {
        return root.all[root.key(screen, path)] ?? null;
    }

    // null: back to the middle
    function put(screen: string, path: string, fit: var): void {
        const next = Object.assign({}, root.all);
        delete next[root.key(screen, path)];
        if (fit)
            next[root.key(screen, path)] = fit;
        root.all = next;
        store.setText(JSON.stringify(next, null, 2));
    }

    FileView {
        id: store

        path: `${Paths.state}/wallpaper-fit.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }
}
