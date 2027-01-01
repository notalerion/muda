// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts with a name, another key for each, and keys of the user's own that start a program (hypr/hyprland/keymap.lua, keys.json).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    required property var apps

    // { id (the shipped key), key (now, "" none), keys (["Win", "V"]), group, text, changed, twin (what else is on this key) }
    property var list: []
    readonly property var own: {
        const own = Object.assign({}, kept.values);
        if (!own.format && "SUPER + P" in own) {
            own["CTRL + SUPER + T"] = own["SUPER + P"];
            delete own["SUPER + P"];
        }
        delete own.format;
        delete own.programs;
        return own;
    }
    // Keys of the user's own: { "firefox": { key, name, told } }, by the id that services.apps.launch takes
    readonly property var programs: {
        const kept = root.stored ?? {};
        return Object.keys(kept).filter(id => typeof kept[id]?.key === "string").reduce((all, id) => Object.assign(all, { [id]: kept[id] }), {});
    }
    readonly property var stored: kept.values.programs
    readonly property var shippedWithoutKey: ({ "screen-off": "System|Screen off", "hold-to-talk": "System|Open the muted microphone while held", "fetch-windows": "Windows|Bring all windows here, again: put them back", "reopen-closed": "Windows|Open the last closed window" })
    // In the list of shortcuts a program has the id "program:firefox"
    readonly property string programMark: "program:"
    // The program that "Give it a key" was pressed on, until the page of Settings takes it
    property string wished: ""
    // The one that waits for its new key
    property string waiting: ""
    // The key it was given, when that has another job already: not kept until it is pressed once more
    property string wanted: ""
    readonly property string wantedBy: root.wanted === "" ? "" : root.othersOn(root.wanted, root.entryOf(root.waiting))
    readonly property string wantedNote: root.wanted === "" ? "" : root.noteOf(root.wantedBy) || Tr.tr("Programs use this key themselves")
    // A letter alone was pressed
    property bool refused: false
    readonly property string asks: root.refused ? Tr.tr("A letter needs Win, Ctrl or Alt with it") : root.wanted === "" ? Tr.tr("Press the new keys") : root.wantedBy === "" ? Tr.tr("Press them again to use them anyway") : Tr.tr("Press them again to use them for both")
    property var users: ({})

    readonly property var groups: ["System", "Windows", "Desktops", "Taskbar", "Programs", "Text", "Media", "Accessibility"]

    // The panel itself, as its key does
    function show(): void {
        Hypr.dispatch('hl.dsp.event("muda-shell>>toggle>>shortcuts")');
    }

    function refresh(): void {
        Hypr.extras.batchRequest(["j/binds"], binds => root.read(binds));
    }

    function wait(id: string): void {
        root.wanted = "";
        root.refused = false;
        root.waiting = id;
        root.hypr(`capture(${id !== ""})`);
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
        const key = root.waiting === "" || event.isAutoRepeat ? "" : root.combine(event);
        if (key === "")
            return false;
        const id = root.waiting;
        if (key === "Escape") {
            root.wait("");
            return true;
        }
        // A letter alone would be gone from every text
        root.refused = !/(CTRL|SUPER|ALT) \+ /.test(key) && !/(^| )(F\d+|Print|Pause)$/.test(key);
        if (root.refused)
            return false;
        const again = root.sort(key) === root.sort(root.wanted);
        const asksFirst = !again && (root.othersOn(key, root.entryOf(id)) !== "" || root.isForPrograms(key) && ![id, root.keyOf(id)].some(k => root.sort(k) === root.sort(key)));
        root.wait(asksFirst ? id : "");
        if (asksFirst)
            root.wanted = key;
        else
            root.set(id, key);
        return true;
    }

    function isForPrograms(key: string): bool {
        return !/SUPER \+ |CTRL \+ ALT \+ |(^| )(Print|Pause)$/.test(key);
    }

    function entryOf(id: string): var {
        return root.list.find(e => e.id === id) ?? { id };
    }

    function isProgram(id: string): bool {
        return id.startsWith(root.programMark);
    }

    // What else is on a key, "?" for what has no name, "" for nothing
    function othersOn(key: string, entry: var): string {
        const others = key === "" ? [] : (root.users[root.sort(key)] ?? []).filter(o => o.id !== entry.id && (o.text !== entry.text || root.isProgram(o.id ?? "") || root.isProgram(entry.id)));
        return others.length === 0 ? "" : others.map(o => o.text).filter(Boolean).join(", ") || "?";
    }

    function noteOf(twin: string): string {
        const names = twin === "?" ? Tr.tr("another program") : twin.split(", ").map(t => Tr.tr(t)).join(", ");
        return twin === "" ? "" : Tr.tr("Also on this key: %1").replace("%1", names);
    }

    // The key something has now, "" for none
    function keyOf(id: string): string {
        return root.isProgram(id) ? root.programs[id.slice(root.programMark.length)]?.key ?? "" : root.own[id] ?? (id in root.shippedWithoutKey ? "" : id);
    }

    function keep(own: var, programs: var): void {
        kept.put(Object.assign({}, own, { format: "2", programs }));
    }

    function setProgram(id: string, about: var): void {
        const next = Object.assign({}, root.programs);
        delete next[id];
        root.keep(root.own, about ? Object.assign(next, { [id]: about }) : next);
    }

    function startProgram(id: string): void {
        const about = root.programs[id];
        if (!about)
            return;
        const gone = root.apps.isGone(id);
        if (gone !== Boolean(about.told))
            root.setProgram(id, Object.assign({}, about, { told: gone }));
        if (!gone)
            root.apps.launch(id);
        else if (!about.told)
            notices.tell(Tr.tr("%1 is not there any more").arg(about.name), Tr.tr("Its key %1 does nothing now.").arg(root.parts(about.key).join(" + ")), "dialog-information", {
                buttons: [["away", Tr.tr("Take the key away")]],
                pressed: () => root.setProgram(id, null)
            });
    }

    function set(id: string, key: string): void {
        if (root.isProgram(id)) {
            const program = id.slice(root.programMark.length);
            root.setProgram(program, key === "" ? null : { key, name: root.apps.isGone(program) ? root.programs[program]?.name ?? program : root.apps.identity(program).name });
            return;
        }
        const next = Object.assign({}, root.own);
        if (root.sort(key) === root.sort(id) || key === "" && id in root.shippedWithoutKey)
            delete next[id];
        else
            next[id] = key;
        root.keep(next, root.programs);
    }

    function reset(id: string): void {
        root.set(id, root.isProgram(id) ? "" : id);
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
        Hypr.extras.message(`eval local ok, k = pcall(require, "hyprland.keymap"); if ok then k.${call} end`);
    }

    function read(binds: var): void {
        const seen = ({});
        const out = [];
        const modNames = [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]];
        const keyOf = b => [...modNames.filter(m => b.modmask & m[0]).map(m => m[1]), b.key || `code:${b.keycode}`].join(" + ");
        const named = b => b.has_description && String(b.description).split("|").length === 3;
        const add = (about, key) => {
            const [group, text, id] = about.split("|");
            if (id && !seen[id]) {
                seen[id] = true;
                out.push({ id: id, key: key, keys: root.parts(key), group: group, text: text, changed: id in root.own, twin: "" });
            }
        };
        for (const b of binds) {
            if (!b.submap && named(b))
                add(b.description, keyOf(b));
        }
        // Without a key they are no binds any more
        for (const id in root.own) {
            const before = root.list.find(e => e.id === id);
            if (!seen[id] && root.own[id] === "" && before)
                add(`${before.group}|${before.text}|${id}`, "");
        }
        for (const id in root.shippedWithoutKey) {
            if (!seen[id])
                add(`${root.shippedWithoutKey[id]}|${id}`, "");
        }
        for (const [id, { key, name }] of Object.entries(root.programs))
            out.push({ id: root.programMark + id, key: key, keys: root.parts(key), group: "Programs", text: name, changed: true, twin: "" });
        const users = ({});
        const use = (key, entry) => {
            const at = root.sort(key);
            users[at] = [...(users[at] ?? []), entry];
        };
        for (const e of out)
            use(e.key, e);
        for (const b of binds) {
            if (!b.submap && !b.release && !named(b) && !/^muda[-:]/.test(b.description ?? ""))
                use(keyOf(b), { text: "" });
        }
        root.users = users;
        for (const e of out) {
            // On a shipped key that belongs to another program's bind nothing is wrong yet
            if (e.changed || users[root.sort(e.key)].some(o => o.changed))
                e.twin = root.othersOn(e.key, e);
        }
        root.list = out;
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            if (root.waiting !== "")
                root.wait("");
        }

        function onTold(topic: string, text: string): void {
            if (topic === "noKeyCame" && root.waiting !== "")
                root.wait("");
            else if (topic === "event" && text.startsWith("programkey."))
                root.startProgram(text.slice(11));
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Shortcuts")
    }

    Kept {
        id: kept

        name: "keys"
        onSaved: {
            root.hypr("read()");
            root.refresh();
        }
    }
}
