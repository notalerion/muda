// SPDX-License-Identifier: GPL-3.0-or-later
// Which part of a picture a screen shows: x, y, zoom and aspect for each screen and picture. x and y go from 0 (left, top)
// to 1; without an entry a screen turned upright shows what matters in the picture (wallpaperfocus.py, asked once for each
// picture), any other one the middle. The aspect is kept so that a film needs not be read first.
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

    property var found: {
        try {
            return JSON.parse(focus.text() || "{}") ?? {};
        } catch (e) {
            return {};
        }
    }
    property var asked: ({})

    // Of a screen turned upright; 0: any other, or none of this name
    function shapeOf(screen: string): real {
        const s = Quickshell.screens.find(s => s.name === screen);
        return s && s.width > 0 && s.height > s.width ? s.width / s.height : 0;
    }

    function shapeKey(path: string, shape: real): string {
        return root.key(shape.toFixed(3), path);
    }

    // What was chosen by hand, else what was found; null: the middle
    function shown(screen: string, path: string): var {
        return root.read(screen, path) ?? root.auto(screen, path);
    }

    function auto(screen: string, path: string): var {
        return root.found[root.shapeKey(path, root.shapeOf(screen))] ?? null;
    }

    function find(screen: string, path: string): void {
        const shape = root.shapeOf(screen);
        if (path === "" || shape === 0)
            return;
        const name = root.shapeKey(path, shape);
        if (root.found[name] || root.asked[name])
            return;
        root.asked[name] = true;
        finder.createObject(root, { name, path, shape });
    }

    Component {
        id: finder

        Process {
            id: proc

            required property string name
            required property string path
            required property real shape

            running: true
            command: ["python3", "-B", Quickshell.shellPath("services/wallpaperfocus.py"), proc.path, String(proc.shape)]
            stdout: StdioCollector {
                // A film cannot be read and gives no text: the middle
                onStreamFinished: {
                    if (text.trim() !== "") {
                        root.found = Object.assign({}, root.found, { [proc.name]: JSON.parse(text) });
                        focus.setText(JSON.stringify(root.found, null, 2));
                    }
                    proc.destroy();
                }
            }
        }
    }

    FileView {
        id: focus

        path: `${Paths.state}/wallpaper-focus.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    // null: back to what is shown without a choice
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
