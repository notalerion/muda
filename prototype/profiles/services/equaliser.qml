// SPDX-License-Identifier: GPL-3.0-or-later
// The equaliser: one set of ten bands for every output, speakers and headphones of one sound card apart.
// PipeWire's own filter-chain does the work, one small program for each output in use where it is on.
// Why this one and how: docs/plans/48-1-found.md, 48-2-plan.md.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "equaliser.js" as Sums

Scope {
    id: root

    property var tr: text => text
    // Given by the shell: PipeWire's name of the output in use, the filters [{ name, id }], a dialog
    // to choose a file as in fonts.qml, and the folder for the settings ("" keeps them in memory)
    property string sink: ""
    property string sinks: ""
    property var filters: []
    property var picker: null
    property string folder: ""

    readonly property var bands: Sums.bands
    readonly property var labels: Sums.labels
    readonly property int range: Sums.range
    // The curve and its ten points, for every style to colour: EqGraph.qml
    readonly property Component graph: Component {
        EqGraph {}
    }

    readonly property var presets: [
        { id: "flat", name: root.tr("Flat"), gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
        { id: "bass", name: root.tr("Bass"), gains: [6, 6, 4.5, 2, 0, 0, 0, 0, 0, 0] },
        { id: "treble", name: root.tr("Treble"), gains: [0, 0, 0, 0, 0, 0.5, 2, 4, 5.5, 6] },
        { id: "voice", name: root.tr("Voice"), gains: [-8, -6, -3, 0, 2, 4, 4.5, 3, 0, -2] },
        { id: "music", name: root.tr("Music"), gains: [4, 3.5, 2, 0, -1.5, -1, 0.5, 2, 3, 3.5] },
        // Steps and directions are in the upper middle; explosions step back
        { id: "games", name: root.tr("Games"), gains: [-2, -1, 0, -1, 0, 1.5, 4, 5, 3, 1] },
        // What goes through walls goes down, speech stays
        { id: "night", name: root.tr("Night"), gains: [-10, -8, -5, -2, 0, 2, 2, 1, -1, -3] },
        ...root.own.map(p => ({ id: `own:${p.name}`, name: p.name, gains: p.gains, own: true }))
    ]

    // Every output: [{ key, name, sink, map, active, able }]. The one in use is `current`
    property var outputs: []
    readonly property string current: root.outputs.find(o => o.sink === root.sink && o.active)?.key ?? ""
    property bool looked: false
    property string missing: ""
    // Why there is no equaliser for this output, "" when there is one
    readonly property string problem: root.missing !== "" ? root.tr("The equaliser needs %1").arg(root.missing) : root.looked && root.current === "" ? root.tr("No output device found") : root.output(root.current)?.able === false ? root.tr("Not for this device: its channels have no names") : ""
    readonly property bool available: root.looked && root.problem === ""

    // For the output in use
    readonly property bool on: root.available && root.isOn(root.current)
    readonly property string presetName: root.nameOf(root.current)

    property string error: ""
    property string message: ""

    property int holders: 0
    property var own: []
    property var stored: ({})

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on) {
            root.error = root.message = "";
            root.look();
        }
    }

    function output(key: string): var {
        return root.outputs.find(o => o.key === key) ?? null;
    }

    function isOn(key: string): bool {
        return root.stored[key]?.on === true;
    }

    function gains(key: string): var {
        return root.stored[key]?.gains ?? Sums.flat();
    }

    // "" once a band was moved by hand
    function preset(key: string): string {
        return root.stored[key]?.preset ?? "flat";
    }

    function nameOf(key: string): string {
        return root.presets.find(p => p.id === root.preset(key))?.name ?? root.tr("Custom");
    }

    function lowering(key: string): real {
        return Sums.lowering(root.gains(key));
    }

    function change(key: string, part: var): void {
        if (key === "")
            return;
        root.error = root.message = "";
        root.stored = Object.assign({}, root.stored, {
            [key]: Object.assign({ on: false, preset: "flat", gains: Sums.flat() }, root.stored[key], part)
        });
        sender.restart();
        saver.restart();
    }

    function setOn(key: string, on: bool): void {
        root.change(key, { on });
    }

    // Choosing or moving something is wanting to hear it
    function pick(key: string, id: string): void {
        const found = root.presets.find(p => p.id === id);
        if (found)
            root.change(key, { on: true, preset: id, gains: [...found.gains] });
    }

    function setBand(key: string, index: int, gain: real): void {
        const next = [...root.gains(key)];
        next[index] = gain;
        const clean = Sums.clean(next);
        if (clean)
            root.change(key, { on: true, preset: "", gains: clean });
    }

    function each(entries: var, change: var): var {
        const out = {};
        for (const key of Object.keys(entries))
            out[key] = change(entries[key]);
        return out;
    }

    // Own presets

    function put(name: string, gains: var): bool {
        const clean = Sums.cleanName(name), values = Sums.clean(gains);
        if (clean === "" || !values)
            return false;
        root.own = [...root.own.filter(p => p.name !== clean), { name: clean, gains: values }].slice(-50);
        saver.restart();
        return true;
    }

    function save(key: string, name: string): bool {
        if (!root.put(name, root.gains(key)))
            return false;
        root.change(key, { preset: `own:${Sums.cleanName(name)}` });
        return true;
    }

    function remove(id: string): void {
        root.own = root.own.filter(p => `own:${p.name}` !== id);
        // Where it is in use it stays as it sounds
        root.stored = root.each(root.stored, e => e.preset === id ? Object.assign({}, e, { preset: "" }) : e);
        saver.restart();
    }

    // A file for somebody else, in Documents. Never over another file
    function share(key: string): void {
        const name = root.nameOf(key);
        root.error = root.message = "";
        writer.command = ["sh", "-c", `dir=$(xdg-user-dir DOCUMENTS 2>/dev/null); [ -d "$dir" ] || dir=$HOME; set -C
            n=; while [ -e "$dir/$1$n.muda-eq.json" ]; do n=$((n + 1)); done
            printf '%s\\n' "$2" >"$dir/$1$n.muda-eq.json" && printf '%s\\n' "$dir/$1$n.muda-eq.json"`, "sh", name.replace(/[\/\\]/g, "-").replace(/^[.-]+/, "") || "preset", JSON.stringify({
                kind: "muda equaliser",
                version: 1,
                name: name,
                bands: Sums.bands,
                gains: root.gains(key)
            }, null, 2)];
        writer.running = true;
    }

    function load(key: string): void {
        root.picker?.(root.tr("Choose an equaliser preset"), ["*.json"], path => {
            root.error = root.message = "";
            reader.key = key;
            reader.command = ["head", "-c", "20000", "--", path];
            reader.running = true;
        });
    }

    Process {
        id: writer

        stdout: SplitParser {
            onRead: path => root.message = root.tr("Saved as %1").arg(path)
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            if (code !== 0)
                root.error = root.tr("The file could not be written");
        }
    }

    Process {
        id: reader

        property string key: ""

        stdout: StdioCollector {
            onStreamFinished: {
                let read = null;
                try {
                    read = JSON.parse(text);
                } catch (e) {}
                if (read?.kind === "muda equaliser" && root.put(read.name, read.gains))
                    root.pick(reader.key, `own:${Sums.cleanName(read.name)}`);
                else
                    root.error = root.tr("This file is no equaliser preset");
            }
        }
    }

    // Kept settings

    FileView {
        id: file

        path: root.folder === "" ? "" : `${root.folder}/equaliser.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                root.own = (Array.isArray(read.own) ? read.own : []).map(p => ({ name: Sums.cleanName(p?.name), gains: Sums.clean(p?.gains) })).filter(p => p.name !== "" && p.gains);
                root.stored = root.each(read.outputs ?? {}, e => ({ on: e?.on === true, preset: String(e?.preset ?? ""), gains: Sums.clean(e?.gains) ?? Sums.flat() }));
            } catch (e) {
                console.warn(`equaliser.json: ${e}`);
            }
        }
    }

    Timer {
        id: saver

        interval: 500
        onTriggered: {
            if (root.folder !== "")
                file.setText(JSON.stringify({ version: 1, outputs: root.stored, own: root.own }, null, 2));
        }
    }

    // Which outputs there are, and which socket each one uses. Looked at while it matters only

    readonly property bool wanted: root.holders > 0 || Object.values(root.stored).some(e => e.on)

    function look(): void {
        if (!looker.running)
            looker.running = true;
        else
            looker.again = true;
    }

    onWantedChanged: {
        if (root.wanted)
            root.look();
    }
    onSinksChanged: {
        if (root.wanted)
            soon.restart();
    }

    Timer {
        id: soon

        interval: 250
        onTriggered: root.look()
    }

    Process {
        id: looker

        property bool again: false

        command: ["sh", "-c", `for p in pipewire pw-cli pactl setpriv; do command -v $p >/dev/null || { echo "missing $p"; exit; }; done
            LC_ALL=C.UTF-8 exec pactl -f json list sinks`]
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
        onExited: { // qmllint disable signal-handler-parameters
            if (!looker.again)
                return;
            looker.again = false;
            soon.restart();
        }
    }

    function read(text: string): void {
        root.missing = text.startsWith("missing ") ? text.slice(8).trim() : "";
        let list = [];
        try {
            if (root.missing === "")
                list = JSON.parse(text);
        } catch (e) {
            // The sound system starts later or again; its list of devices will tell
            return;
        }
        const found = [];
        for (const s of list.filter(s => !s.name.startsWith("muda-eq"))) {
            const device = String(s.description || s.name);
            const ports = (s.ports ?? []).filter(p => p.availability !== "not available" || p.name === s.active_port);
            const able = Sums.config(s.name, s.channel_map, Sums.flat()) !== null;
            // The names of sockets count, also while only one is plugged in
            if ((s.ports ?? []).length < 2)
                found.push({ key: s.name, name: device, sink: s.name, map: s.channel_map, active: true, able });
            else
                for (const p of ports)
                    found.push({ key: `${s.name}|${p.name}`, name: `${p.description || p.name} (${device})`, sink: s.name, map: s.channel_map, active: p.name === s.active_port, able });
        }
        if (JSON.stringify(found) !== JSON.stringify(root.outputs))
            root.outputs = found;
        root.looked = true;
    }

    // Says when a plug goes in or out
    Process {
        id: plugs

        readonly property bool needed: root.wanted && root.looked && root.missing === ""

        running: needed
        command: ["setpriv", "--pdeathsig", "TERM", "env", "LC_ALL=C.UTF-8", "pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => {
                if (/'change' on (card|sink) /.test(line))
                    soon.restart();
            }
        }
        // The sound system was started again
        onExited: plugsAgain.restart() // qmllint disable signal-handler-parameters
    }

    Timer {
        id: plugsAgain

        interval: 3000
        onTriggered: {
            plugs.running = Qt.binding(() => plugs.needed);
            if (root.wanted)
                root.look();
        }
    }

    // The filters. The text of a new one has the bands as they are at its start; after that they are sent

    readonly property var running: root.outputs.filter(o => o.active && o.able && root.isOn(o.key))

    onFiltersChanged: sender.restart()
    onRunningChanged: sender.restart()

    Instantiator {
        model: ScriptModel {
            values: root.running.map(o => `${o.sink}\n${o.map}`)
        }

        delegate: Process {
            id: filter

            required property string modelData
            readonly property var parts: modelData.split("\n")
            property int falls: 0
            // It ends when the sound system is started again; five times, then something is wrong
            readonly property Timer again: Timer {
                interval: 3000
                onTriggered: filter.running = true
            }

            Component.onCompleted: {
                const now = root.running.find(o => o.sink === parts[0]);
                // Its own folder, only for this user, gone when the user signs out
                command = ["setpriv", "--pdeathsig", "TERM", "sh", "-c", `umask 077; dir=\${XDG_RUNTIME_DIR:?}/muda-eq; mkdir -p "$dir"
                    file=$dir/$(printf %s "$1" | cksum | cut -d " " -f 1).conf
                    printf %s "$2" >"$file"; exec pipewire -c "$file"`, "sh", parts[0], Sums.config(parts[0], parts[1], root.gains(now?.key ?? ""))];
                running = true;
            }
            stderr: SplitParser {
                onRead: line => console.warn(`Equaliser: ${line}`)
            }
            onExited: code => { // qmllint disable signal-handler-parameters
                console.warn(`Equaliser ended with ${code}`);
                if (++filter.falls <= 5)
                    filter.again.restart();
                else
                    root.error = root.tr("The equaliser stopped; the sound goes on without it");
            }
        }
    }

    Timer {
        id: sender

        interval: 60
        onTriggered: {
            for (const o of root.running) {
                const filter = root.filters.find(f => f.name === `muda-eq.${o.sink}`);
                if (filter)
                    Quickshell.execDetached(["pw-cli", "set-param", String(filter.id), "Props", Sums.params(root.gains(o.key))]);
            }
        }
    }
}
