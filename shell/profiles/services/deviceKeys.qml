// SPDX-License-Identifier: GPL-3.0-or-later
// Special keys: which keys the keyboards have, what each one does, "press the key", and a layout for one
// keyboard alone. modules/device-keys does the work; without that folder there is nothing to show.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.utils
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n

Scope {
    id: root

    // Set by Services
    property var inputs: null
    property var network: null
    property var layouts: null
    property var apps: null
    property var shortcuts: null

    readonly property string folder: `${Paths.modules}/device-keys`
    readonly property bool available: root.actions.length > 0
    property bool ready: false
    property string error: ""
    readonly property bool busy: helper.busy

    // { code, board, name, place, by, event, driver, own, job, chosen, instead, twin }; see keys.py
    property var keys: []
    // { id, name, internal, away }
    property var boards: []
    property bool presets: true
    // { board: { layout, variant } }
    property var ownLayouts: ({})

    // { id, name, group }
    property var actions: []
    readonly property var groups: [...new Set(root.actions.map(a => a.group))]
    // Kinds of jobs, for a list to choose from
    readonly property var kinds: [
        { id: "action", name: Tr.tr("Something of this desktop") },
        { id: "program", name: Tr.tr("Open a program") },
        { id: "keys", name: Tr.tr("Press a shortcut") },
        { id: "text", name: Tr.tr("Write a text") },
        { id: "macro", name: Tr.tr("Several things in a row") },
        { id: "nothing", name: Tr.tr("Nothing") }
    ]

    readonly property var kindChoices: root.kinds.map(k => ({ text: k.name, value: k.id }))
    readonly property var stepChoices: [...root.kindChoices.filter(k => k.value !== "macro" && k.value !== "nothing"), { text: Tr.tr("Wait a moment"), value: "wait" }]
    readonly property var actionChoices: root.actions.map(a => ({ text: `${a.group}: ${a.name}`, value: a.id }))
    readonly property var programChoices: root.programs.map(p => ({ text: p.name, value: p.id }))
    readonly property var layoutChoices: (root.layouts?.all ?? []).map(l => ({ text: l.name, value: root.layoutCode(l) }))

    function layoutCode(layout: var): string {
        return layout ? `${layout.layout}:${layout.variant}` : "";
    }

    function layoutOf(board: string): string {
        return root.layoutCode(root.ownLayouts[board]);
    }

    function refresh(): void {
        root.ask(["status"]);
    }

    function boardName(id: string): string {
        return id === "all" ? Tr.tr("Every keyboard") : root.boards.find(b => b.id === id)?.name ?? id.replace(/^name:/, "");
    }

    // The keys of one keyboard; "all": those that do the same on every keyboard
    function of(board: string): var {
        return root.keys.filter(k => k.board === board);
    }

    // The same in groups, for the page: [{ title, keys }]
    function sections(board: string): var {
        const out = [];
        for (const k of root.of(board)) {
            const title = k.own ? Tr.tr("Added by you") : k.driver || (k.board === "all" ? Tr.tr("Usual keys") : root.boardName(k.board));
            const group = out.find(g => g.title === title);
            if (group)
                group.keys.push(k);
            else
                out.push({ title, keys: [k] });
        }
        return out;
    }

    // For a choice: every keyboard, and each one
    readonly property var places: [{ text: Tr.tr("Every keyboard"), value: "all" }, ...root.boards.map(b => ({ text: b.name, value: b.id }))]

    // In words
    function describe(job: var): string {
        if (!job)
            return Tr.tr("The program in front decides");
        switch (job.do) {
        case "action":
            return root.actions.find(a => a.id === job.id)?.name ?? job.id;
        case "program":
            return Tr.tr("Open %1").arg(job.name || job.app);
        case "keys":
            return Tr.tr("Press %1").arg(job.keys);
        case "text":
            return Tr.tr("Write “%1”").arg(job.text.length > 40 ? `${job.text.slice(0, 40)}…` : job.text);
        case "macro":
            return job.steps.map(s => root.describe(s)).join(", ");
        case "wait":
            return Tr.tr("wait %1 ms").arg(job.ms);
        }
        return Tr.tr("Nothing");
    }

    // What the user has to know about a key; "" if there is nothing
    function note(key: var): string {
        if (key.by === "kernel")
            return Tr.tr("The computer does this by itself, it cannot be changed");
        const notes = [];
        if (key.event)
            notes.push(Tr.tr("New kernels do this by themselves and ignore a choice here"));
        if (key.instead)
            notes.push(Tr.tr("Instead of: %1").arg(root.describe({ do: "action", id: key.instead })));
        if (key.twin)
            notes.push(Tr.tr("A shortcut of the desktop is on this key too"));
        return notes.join(". ");
    }

    function facts(key: var): var {
        return key ? [root.describe(key.job), root.note(key)].filter(Boolean) : [];
    }

    function set(board: string, code: string, job: var): void {
        root.ask(["set", board, code, JSON.stringify(job)]);
    }

    function reset(board: string, code: string): void {
        root.ask(["reset", board, code]);
    }

    function resetAll(board: string): void {
        root.ask(["reset", board]);
    }

    function add(board: string, code: string, name: string): void {
        root.ask(["add", board, code, name]);
    }

    function remove(board: string, code: string): void {
        root.ask(["remove", board, code]);
    }

    function setPresets(on: bool): void {
        root.ask(["presets", on ? "on" : "off"]);
    }

    // "" for the layout of the system
    function setLayout(board: string, code: string): void {
        root.ask(["layout", board, ...(code ? [code] : [])]);
    }

    function ask(args: var): void {
        helper.call(args, answer => root.take(answer));
    }

    function take(answer: var): void {
        root.error = answer.ok ? "" : Tr.tr(answer.error ?? "That did not work");
        if (!answer.ok)
            return;
        root.keys = answer.keys.map(k => Object.assign(k, { name: Tr.tr(k.name) }));
        root.boards = answer.boards;
        root.presets = answer.presets;
        root.ownLayouts = answer.layouts;
        if (root.layouts)
            root.layouts.apart = answer.ownLayout;
        root.ready = true;
    }

    // The key whose job is being chosen: { board, code }, null for none
    property var edited: null
    readonly property var editedKey: root.edited ? root.keys.find(k => k.board === root.edited.board && k.code === root.edited.code) ?? root.fresh(root.edited) : null
    // Which kind of job the page asks for now, and inside of "several things" the kind of the next one
    property string kind: ""
    property string stepKind: ""
    readonly property bool several: root.kind === "macro"
    readonly property string asked: root.several ? root.stepKind : root.kind
    readonly property var steps: root.editedKey?.job?.do === "macro" ? root.editedKey.job.steps : []

    // One nobody knew until now
    function fresh(at: var): var {
        const other = root.keys.find(k => k.code === at.code);
        return { code: at.code, board: at.board, name: other?.name ?? at.code, place: "", by: other?.by ?? "", event: "", driver: "", own: false, job: other?.job ?? null, chosen: false, instead: "", twin: "" };
    }

    function edit(board: string, code: string): void {
        root.forget();
        root.edited = { board, code };
        root.kind = root.editedKey.job?.do ?? "";
        root.stepKind = "";
    }

    function close(): void {
        root.forget();
        root.edited = null;
    }

    function setKind(kind: string): void {
        root.kind = kind;
        root.stepKind = "";
        if (kind === "nothing")
            root.choose({ do: "nothing" });
    }

    // The job of the edited key, or one more of its several
    function choose(job: var): void {
        if (!root.edited)
            return;
        if (root.several) {
            root.stepKind = "";
            root.setSteps([...root.steps, job]);
        } else {
            root.set(root.edited.board, root.edited.code, job);
        }
    }

    function chooseAction(id: string): void {
        root.choose({ do: "action", id });
    }

    function chooseProgram(id: string): void {
        root.choose({ do: "program", app: id, name: root.programs.find(p => p.id === id)?.name ?? "" });
    }

    function chooseStep(kind: string): void {
        if (kind === "wait")
            root.choose({ do: "wait", ms: 300 });
        else
            root.stepKind = kind;
    }

    function dropStep(index: int): void {
        root.setSteps(root.steps.filter((s, i) => i !== index));
    }

    function undoEdited(): void {
        const { board, code } = root.edited;
        root.reset(board, code);
        root.close();
    }

    function setSteps(steps: var): void {
        if (steps.length > 0)
            root.set(root.edited.board, root.edited.code, { do: "macro", steps });
        else
            root.reset(root.edited.board, root.edited.code);
    }

    // Programs to choose from: { id, name }
    readonly property var installed: (root.apps?.entries ?? []).length > 0 ? root.apps.entries : Programs.list
    readonly property var programs: root.asked !== "program" ? [] : root.installed.filter(e => e?.id && e.name && !e.noDisplay).map(e => ({ id: String(e.id), name: String(e.name) })).sort((a, b) => a.name.localeCompare(b.name))

    // "Press the key". learning: "key" or "shortcut" while it waits; heard: { board, code, name, known } once a key came
    property string learning: ""
    property bool silent: false // ten seconds and no key
    property var heard: null
    property string from: ""

    function learn(what: string): void {
        root.heard = null;
        root.from = "";
        root.error = "";
        root.silent = false;
        root.learning = what;
        root.hypr("learn(true)");
        patience.restart();
    }

    function stop(): void {
        if (root.learning !== "")
            root.hypr("learn(false)");
        root.learning = "";
        patience.stop();
    }

    function forget(): void {
        root.stop();
        root.heard = null;
        root.silent = false;
    }

    // From Keys.onPressed of the page. True when it took the key
    function pressed(event: var): bool {
        if (root.learning === "")
            return false;
        if (event.isAutoRepeat)
            return true;
        const key = root.shortcuts?.combine(event) ?? "";
        if (key === "Escape") {
            root.forget();
        } else if (root.learning === "shortcut") {
            if (key !== "") {
                root.stop();
                root.choose({ do: "keys", keys: key });
            }
        } else if (key !== "" && event.nativeScanCode > 0) {
            root.stop();
            // Hyprland's word about the keyboard can come a moment later
            naming.code = `code:${event.nativeScanCode}`;
            naming.restart();
        }
        return true;
    }

    // The key that was heard gets a name, and then a job
    function adopt(name: string): void {
        const { board, code, known } = root.heard;
        if (!known)
            root.add(board, code, name);
        // What a USB keyboard has goes with it, the rest belongs to the computer
        const place = known ? root.keys.find(k => k.code === code && k.board === board) ?? { board: "all" } : { board: board.startsWith("name:") ? "all" : board };
        root.edit(place.board, code);
    }

    function hypr(call: string): void {
        Hypr.extras.message(`eval if MUDA_KEYS then MUDA_KEYS.${call} end`);
    }

    Timer {
        id: patience

        interval: 9500
        onTriggered: {
            root.stop();
            root.silent = true;
        }
    }

    Timer {
        id: naming

        property string code: ""

        interval: 150
        onTriggered: helper.call(["name", naming.code, root.from], answer => {
            if (!answer.ok) {
                root.error = Tr.tr(answer.error);
                return;
            }
            const known = root.keys.find(k => k.code === answer.code);
            root.heard = { board: answer.board, code: answer.code, name: known?.name ?? "", known: Boolean(known) };
        })
    }

    HelperProcess {
        id: helper

        script: `file://${root.folder}/keys.py`
    }

    FileView {
        path: `${root.folder}/actions.json`
        printErrors: false
        onLoaded: {
            try {
                root.actions = JSON.parse(text()).actions.map(a => ({ id: a.id, name: Tr.tr(a.name), group: Tr.tr(a.group) }));
                root.refresh();
            } catch (e) {
                console.warn(`Special keys: ${e}`);
            }
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            // A keyboard was plugged in: Hyprland tells its layout
            if (event.name === "activelayout") {
                const name = String(event.data ?? "").split(",")[0];
                if (root.available && !root.seen.includes(name)) {
                    root.seen = [...root.seen, name];
                    plugged.restart();
                }
            }
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic !== "event" || !text.startsWith("keys."))
                return;
            const word = text.slice(5);
            if (word.startsWith("from."))
                root.from = word.slice(5);
            else if (word.startsWith("program."))
                root.apps?.launch(word.slice(8));
            else if (word === "airplane")
                root.network?.setAirplane(!root.network.airplane);
            else if (word.startsWith("touchpad"))
                root.inputs?.set("touchpad", word === "touchpad" ? !root.inputs.values.touchpad : word === "touchpadOn");
        }
    }

    property var seen: []

    Timer {
        id: plugged

        interval: 800
        onTriggered: root.refresh()
    }
}
