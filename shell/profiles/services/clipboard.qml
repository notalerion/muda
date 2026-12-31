// SPDX-License-Identifier: GPL-3.0-or-later
// Clipboard history, text and pictures: at most 50, never what a password manager marks as secret
// (wl-paste tells cliphist, which leaves it out). Where it is kept: plugins/muda-core/src/clipboard.rs.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Scope {
    id: root

    // False without cliphist or wl-clipboard
    property bool available: true
    readonly property bool enabled: kept.values.enabled !== false
    // Copies are not kept for now; what is there stays. Until the end of the session
    property bool paused: false
    // Set by a button just before it opens the panel, taken by the panel: { x, y, side ("top", "bottom"
    // or "left"), menu }, where on the screen it belongs. Null is the usual place
    property var place: null
    // { key, kind ("text" or "image"), text, picture (a path), pinned }, newest first; after refresh()
    property var items: []
    property string error: ""
    readonly property bool busy: helper.running

    property int holders: 0

    readonly property bool loaded: kept.settled
    property var queue: []
    readonly property string runtime: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-clipboard`
    readonly property string state: Paths.kept

    function takePlace(): var {
        const place = root.place;
        root.place = null;
        return place;
    }

    // A panel that shows the list, from when it is built until it is gone
    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
    }

    function letPicturesGo(): void {
        root.items = root.items.map(item => Object.assign({}, item, { picture: "" }));
        root.run("rest", "");
    }

    function refresh(): void {
        root.run("list", "");
    }

    // Into the window that has the keyboard once the panel is closed
    function paste(key: string): void {
        root.run("paste", key);
    }

    function copy(key: string): void {
        root.run("copy", key);
    }

    function setPinned(key: string, on: bool): void {
        root.run(on ? "pin" : "unpin", key);
    }

    function remove(key: string): void {
        root.run("delete", key);
    }

    // All but the pinned ones
    function clear(): void {
        root.run("clear", "");
    }

    // Off also forgets what is there, except the pinned ones
    function setEnabled(on: bool): void {
        kept.change({ enabled: on });
        if (!on)
            root.clear();
    }

    function run(action: string, key: string): void {
        const last = root.queue[root.queue.length - 1];
        if (action === "list" && last?.[0] === "list")
            return;
        root.queue = [...root.queue, key === "" ? [action] : [action, key]];
        root.next();
    }

    function next(): void {
        if (helper.running || root.queue.length === 0)
            return;
        const args = root.queue[0];
        root.queue = root.queue.slice(1);
        helper.command = [Paths.core, "clipboard", ...args];
        helper.running = true;
    }

    Timer {
        interval: 60000
        running: root.holders === 0 && root.items.some(item => item.picture !== "")
        onTriggered: root.letPicturesGo()
    }

    Process {
        id: helper

        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            try {
                const said = JSON.parse(answer.text);
                root.error = said.ok ? "" : String(said.error);
                if (said.items)
                    root.items = said.items;
            } catch (e) {
                root.error = String(e);
            }
            root.next();
        }
    }

    Kept {
        id: kept

        name: "clipboard"
    }

    component Watcher: Process {
        id: watcher

        required property string type

        running: root.loaded && root.enabled && !root.paused && root.available
        // Ends with the shell, also when that crashes
        command: ["sh", "-c", 'for t in cliphist wl-paste setpriv; do command -v $t >/dev/null || exit 127; done; umask 077; mkdir -p "$1"; exec setpriv --pdeathsig TERM wl-paste --type "$2" --watch cliphist -db-path "$1/history.db" -max-items 50 store', "sh", root.runtime, watcher.type]
        onExited: code => { // qmllint disable signal-handler-parameters
            if (code === 127)
                root.available = false;
            else if (root.enabled && !root.paused)
                again.start();
        }
    }

    Watcher {
        id: texts

        type: "text"
    }

    Watcher {
        id: pictures

        type: "image"
    }

    // The binding of `running` is gone once a process ended by itself
    Timer {
        id: again

        interval: 5000
        onTriggered: {
            for (const w of [texts, pictures])
                w.running = Qt.binding(() => root.loaded && root.enabled && !root.paused && root.available);
        }
    }
}
