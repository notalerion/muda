// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at hyprland-share-picker of xdg-desktop-portal-hyprland 1.5.0
// A program wants to see the screen: the portal starts share.py, which asks here. A style draws `entries`; nothing is chosen
// beforehand, and a panel that closes refuses. Names and titles come from other programs: only ever plain text.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services
import qs.pieces

Scope {
    id: root

    required property var wm
    required property var apps

    readonly property int searchFrom: 12
    property var question: null
    property Socket asker: null
    property bool open: false
    property bool marking: false
    property bool remember: false
    // Keys and clicks that were meant for the window before count for nothing
    readonly property bool listening: root.open && !root.marking && !startled.running
    property string query: ""
    // -1: nothing yet; after the last entry stands "remember"
    property int index: -1

    readonly property bool searchable: (root.question?.windows.length ?? 0) >= root.searchFrom
    readonly property var windows: (root.question?.windows ?? []).map(w => ({ kind: "window", id: w.id, address: w.address, app: w.app, name: root.apps.identity(w.app).name || w.app, title: w.title || w.app }))
    readonly property var places: [
        ...(root.question?.screens ?? []).map(s => ({ kind: "screen", screen: s.name, title: s.name })),
        ...(root.question?.screens.length ? [{ kind: "region", title: "" }] : [])
    ]
    readonly property var entries: [...(root.query.trim() ? [] : root.places), ...Find.find(root.windows, root.query, w => `${w.name} ${w.title}`)]
    readonly property var chosen: root.entries[root.index] ?? null
    readonly property bool atRemember: root.open && root.index === root.entries.length

    signal asked
    signal ended

    onQueryChanged: root.index = -1
    onAsked: startled.restart()
    onMarkingChanged: startled.restart()

    function windowOf(entry: var): var {
        return root.wm.toplevels.find(w => w.address === entry?.address) ?? null;
    }

    function screenOf(entry: var): var {
        return Quickshell.screens.find(s => s.name === entry?.screen) ?? null;
    }

    function begin(socket: Socket, text: string): void {
        const question = Json.read(text, null, "share");
        if (!Array.isArray(question?.windows) || !Array.isArray(question?.screens)) {
            socket.connected = false;
            return;
        }
        root.answer(null);
        root.asker = socket;
        root.query = "";
        root.index = -1;
        root.remember = question.remember === true;
        root.question = question;
        root.open = true;
        if (SessionManager.locked) {
            root.answer(null);
            return;
        }
        root.say({ open: true });
        root.asked();
    }

    function say(what: var): void {
        root.asker?.write(`${JSON.stringify(what)}\n`);
        root.asker?.flush();
    }

    function answer(choice: var): void {
        if (!root.open)
            return;
        root.say({ answer: choice ? Object.assign({ remember: root.remember }, choice) : null });
        root.end();
    }

    // Without an answer share.py takes Hyprland's own picker
    function giveUp(): void {
        const socket = root.asker;
        root.end();
        if (socket)
            socket.connected = false;
    }

    function end(): void {
        if (!root.open)
            return;
        root.asker = null;
        root.open = false;
        root.marking = false;
        root.ended();
    }

    function dismissed(): void {
        if (!root.marking)
            root.answer(null);
    }

    function click(index: int): void {
        if (!root.listening)
            return;
        root.index = index;
        if (root.chosen?.kind === "region")
            root.submit();
    }

    function toggleRemember(): void {
        if (root.listening)
            root.remember = !root.remember;
    }

    function submit(): void {
        const entry = root.listening ? root.chosen : null;
        if (entry?.kind === "region")
            root.marking = true;
        else if (entry)
            root.answer(entry.kind === "window" ? { kind: "window", id: entry.id } : { kind: "screen", screen: entry.screen });
    }

    function marked(screen: string, area: rect): void {
        root.answer({ kind: "region", screen, area: { x: area.x, y: area.y, width: area.width, height: area.height } });
    }

    function below(columns: int): int {
        const last = root.entries.length - 1;
        if (root.index < 0)
            return 0;
        return Math.floor(root.index / columns) < Math.floor(last / columns) ? Math.min(root.index + columns, last) : last + 1;
    }

    function above(columns: int): int {
        return root.atRemember ? Math.max(0, root.index - 1) : root.index >= columns ? root.index - columns : root.index;
    }

    // Whether the key was one of the list
    function press(key: int, columns: int): bool {
        if (!root.listening)
            return key !== Qt.Key_Escape;
        const last = root.entries.length;
        const typing = root.query !== "";
        if (key === Qt.Key_Return || key === Qt.Key_Enter || (key === Qt.Key_Space && root.atRemember)) {
            if (root.atRemember)
                root.toggleRemember();
            else
                root.submit();
        } else if (key === Qt.Key_Down) {
            root.index = root.below(columns);
        } else if (key === Qt.Key_Up) {
            root.index = root.above(columns);
        } else if (key === Qt.Key_Tab) {
            root.index = (root.index + 1) % (last + 1);
        } else if (key === Qt.Key_Backtab) {
            root.index = root.index <= 0 ? last : root.index - 1;
        } else if (key === Qt.Key_Right && !typing) {
            root.index = Math.min(last, root.index + 1);
        } else if (key === Qt.Key_Left && !typing) {
            root.index = Math.max(0, root.index - 1);
        } else {
            return false;
        }
        return true;
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                root.answer(null);
        }
    }

    Timer {
        id: startled

        interval: 1000
    }

    Timer {
        id: stillHere

        interval: 20000
        repeat: true
        running: root.open
        onTriggered: root.say({ open: true })
    }

    SocketServer {
        active: Boolean(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-share-${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}.sock`
        handler: Socket {
            id: socket

            parser: SplitParser {
                onRead: text => root.begin(socket, text)
            }
            onConnectedChanged: {
                if (!socket.connected && root.asker === socket)
                    root.end();
            }
        }
    }
}
