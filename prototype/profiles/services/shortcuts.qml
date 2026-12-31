// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts with a name, and another key for each (hypr/hyprland/keymap.lua, keys.json).
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    // { id (the shipped key), key (now, "" none), keys (["Win", "V"]), group, text, changed, twin (what else is on this key) }
    property var list: []
    property var own: ({})
    // The one that waits for its new key
    property string waiting: ""

    readonly property var groups: ["System", "Windows", "Desktops", "Taskbar", "Programs", "Text", "Media", "Accessibility"]

    // The panel itself, as its key does
    function show(): void {
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.event("muda-shell>>toggle>>shortcuts")']);
    }

    function refresh(): void {
        asker.running = true;
    }

    function wait(id: string): void {
        root.waiting = id;
        root.hypr(`capture(${id !== ""})`);
        if (id !== "")
            timeout.restart();
        else
            timeout.stop();
    }

    // The keys of an event as they are written here, "CTRL + C"; "" while only Shift and the like are down
    function combine(event: var): string {
        const alone = [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_AltGr, Qt.Key_CapsLock];
        if (alone.includes(event.key))
            return "";
        const mods = [];
        if (event.modifiers & Qt.ControlModifier)
            mods.push("CTRL");
        if (event.modifiers & Qt.MetaModifier)
            mods.push("SUPER");
        if (event.modifiers & Qt.AltModifier)
            mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier)
            mods.push("SHIFT");
        const letter = event.key >= Qt.Key_A && event.key <= Qt.Key_Z ? String.fromCharCode(event.key) : "";
        const f = event.key >= Qt.Key_F1 && event.key <= Qt.Key_F24 ? `F${event.key - Qt.Key_F1 + 1}` : "";
        const name = letter || f || root.special[event.key] || (event.nativeScanCode > 0 ? `code:${event.nativeScanCode}` : "");
        return name === "" ? "" : [...mods, name].join(" + ");
    }

    // A key pressed while waiting, from Keys.onPressed. True once it was enough for a shortcut
    function pressed(event: var): bool {
        const key = root.waiting === "" ? "" : root.combine(event);
        if (key === "")
            return false;
        const id = root.waiting;
        if (key === "Escape") {
            root.wait("");
            return true;
        }
        // A letter alone would be gone from every text
        if (!/(CTRL|SUPER|ALT) \+ /.test(key) && !/(^| )(F\d+|Print|Pause)$/.test(key))
            return false;
        root.wait("");
        root.set(id, key);
        return true;
    }

    function set(id: string, key: string): void {
        const next = Object.assign({}, root.own);
        if (root.sort(key) === root.sort(id))
            delete next[id];
        else
            next[id] = key;
        root.own = next;
        file.setText(JSON.stringify(Object.assign({}, next, { format: "2" })));
    }

    function reset(id: string): void {
        root.set(id, id);
    }

    function resetAll(): void {
        root.own = ({});
        file.setText('{"format":"2"}');
    }

    readonly property var special: ({
            [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down",
            [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab", [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Return",
            [Qt.Key_Escape]: "Escape", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Backspace]: "BackSpace",
            [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Page_Up", [Qt.Key_PageDown]: "Page_Down",
            [Qt.Key_Print]: "Print", [Qt.Key_Pause]: "Pause"
        })
    // Places on the keyboard, written as on a US one
    readonly property string row: "1234567890-="
    readonly property var labels: ({
            super: "Win", ctrl: "Ctrl", alt: "Alt", shift: "Shift", left: "←", right: "→", up: "↑", down: "↓",
            period: ".", comma: ",", semicolon: ";", slash: "/", backslash: "\\", minus: "-", equal: "+", space: "Space",
            kp_add: "Num +", kp_subtract: "Num -", page_up: "PgUp", page_down: "PgDn", escape: "Esc", print: "PrtScn",
            delete: "Del", mouse_down: "Wheel ↓", mouse_up: "Wheel ↑", "code:34": "[", "code:35": "]", "code:47": ";",
            "code:48": "'", "code:49": "`", "code:51": "\\", "code:59": ",", "code:60": ".", "code:61": "/", super_l: "Win"
        })

    function parts(key: string): var {
        const order = ["super", "ctrl", "alt", "shift"];
        const all = key.toLowerCase().split("+").map(p => p.trim()).filter(Boolean);
        const mods = order.filter(m => all.includes(m));
        const rest = all.filter(p => !order.includes(p) && !(p === "super_l" && mods.length > 0));
        return [...mods, ...rest].map(p => {
            const code = Number(p.replace(/^code:/, ""));
            return root.labels[p] ?? (p.startsWith("code:") && code >= 10 && code < 22 ? root.row[code - 10] : p.length > 1 ? p[0].toUpperCase() + p.slice(1) : p.toUpperCase());
        });
    }

    function sort(key: string): string {
        return root.parts(key).sort().join("+");
    }

    function hypr(call: string): void {
        Quickshell.execDetached(["hyprctl", "eval", `local ok, k = pcall(require, "hyprland.keymap"); if ok then k.${call} end`]);
    }

    function read(binds: var): void {
        const seen = ({});
        const out = [];
        const modNames = [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]];
        const keyOf = b => [...modNames.filter(m => b.modmask & m[0]).map(m => m[1]), b.key || `code:${b.keycode}`].join(" + ");
        const add = (about, key) => {
            const [group, text, id] = about.split("|");
            if (id && !seen[id]) {
                seen[id] = true;
                out.push({ id: id, key: key, keys: root.parts(key), group: group, text: text, changed: id in root.own, twin: "" });
            }
        };
        for (const b of binds) {
            if (b.has_description && !b.submap && String(b.description).split("|").length === 3)
                add(b.description, keyOf(b));
        }
        // Without a key they are no binds any more
        for (const id in root.own) {
            const before = root.list.find(e => e.id === id);
            if (!seen[id] && root.own[id] === "" && before)
                add(`${before.group}|${before.text}|${id}`, "");
        }
        const users = ({});
        for (const e of out) {
            const at = root.sort(e.key);
            users[at] = [...(users[at] ?? []), e];
        }
        for (const b of binds) {
            const same = users[root.sort(keyOf(b))];
            if (!b.has_description && !b.submap && !b.release && same)
                same.push({ text: "" });
        }
        for (const e of out) {
            const others = e.key === "" ? [] : users[root.sort(e.key)].filter(o => o !== e && (o.text !== e.text));
            // On a shipped key that belongs to another program's bind nothing is wrong yet
            if (others.length > 0 && (e.changed || others.some(o => o.changed)))
                e.twin = others.map(o => o.text).filter(Boolean).join(", ") || "?";
        }
        root.list = out;
    }

    Timer {
        id: timeout

        interval: 9500
        onTriggered: root.wait("")
    }

    Process {
        id: asker

        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.read(JSON.parse(text));
                } catch (e) {
                    console.warn(`Shortcuts: ${e}`);
                }
            }
        }
    }

    Timer {
        id: again

        interval: 150
        onTriggered: asker.running = true
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/keys.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object" && !Array.isArray(read)) {
                    if (!read.format && "SUPER + P" in read) {
                        read["CTRL + SUPER + T"] = read["SUPER + P"];
                        delete read["SUPER + P"];
                    }
                    delete read.format;
                    root.own = read;
                }
            } catch (e) {}
        }
        onSaved: {
            root.hypr("read()");
            again.restart();
        }
    }
}
