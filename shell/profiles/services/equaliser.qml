// SPDX-License-Identifier: GPL-3.0-or-later
// The equaliser and the leveller of quiet and loud, for every output, speakers and headphones of one sound card apart.
// PipeWire's own filter-chain does the work, one small program for each output in use where it is on.
// Why this one and how: docs/plans/48-1-found.md, 48-2-plan.md.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import qs.utils
import "equaliser.js" as Sums
import Caelestia.I18n
import qs.services

Scope {
    id: root

    // PipeWire's name of the output in use, the filters [{ name, id }]
    readonly property string sink: Audio.sink?.name ?? ""
    property var names: null
    readonly property var filters: Audio.filters

    readonly property var bands: Sums.bands
    readonly property var labels: Sums.labels
    readonly property int range: Sums.range
    // The curve and its ten points, for every style to colour: EqGraph.qml
    readonly property Component graph: Component {
        EqGraph {}
    }

    readonly property var presets: [
        { id: "flat", name: Tr.tr("Flat"), gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
        { id: "bass", name: Tr.tr("Bass"), gains: [6, 6, 4.5, 2, 0, 0, 0, 0, 0, 0] },
        { id: "treble", name: Tr.tr("Treble"), gains: [0, 0, 0, 0, 0, 0.5, 2, 4, 5.5, 6] },
        { id: "voice", name: Tr.tr("Voice"), gains: [-8, -6, -3, 0, 2, 4, 4.5, 3, 0, -2] },
        { id: "music", name: Tr.tr("Music"), gains: [4, 3.5, 2, 0, -1.5, -1, 0.5, 2, 3, 3.5] },
        // Steps and directions are in the upper middle; explosions step back
        { id: "games", name: Tr.tr("Games"), gains: [-2, -1, 0, -1, 0, 1.5, 4, 5, 3, 1] },
        // What goes through walls goes down, speech stays
        { id: "night", name: Tr.tr("Night"), gains: [-10, -8, -5, -2, 0, 2, 2, 1, -1, -3] },
        ...root.own.map(p => ({ id: `own:${p.name}`, name: p.name, gains: p.gains, own: true }))
    ]

    // Every output: [{ key, name, sink, map, active, able }]. The one in use is `current`
    readonly property var outputs: {
        const all = (root.names?.all ?? []).filter(s => s.kind === "out" && !s.id.startsWith("muda-"));
        // The names of sockets count, also while only one is plugged in
        const many = socket => all.filter(s => s.id === socket.id).length > 1;
        return all.filter(s => s.now || s.plugged !== false).map(s => ({
                    key: many(s) ? `${s.id}|${s.port}` : s.id,
                    name: root.names.nameOfSocket(s.id, s.port) || (many(s) ? `${s.word || s.port} (${Audio.names[s.id]})` : Audio.names[s.id] ?? s.id),
                    sink: s.id,
                    map: s.map,
                    active: s.now,
                    able: Sums.placesOf(s.map) !== null
                }));
    }
    readonly property string current: root.outputs.find(o => o.sink === root.sink && o.active)?.key ?? ""
    property bool checked: false
    readonly property bool looked: root.checked && Boolean(root.names?.looked)
    property string missing: ""
    // Why there is no equaliser for this output, "" when there is one
    readonly property string problem: root.missing !== "" ? Tr.tr("The equaliser needs %1").arg(root.missing) : root.looked && root.current === "" ? Tr.tr("No output device found") : root.output(root.current)?.able === false ? Tr.tr("Not for this device: its channels have no names") : ""
    readonly property bool available: root.looked && root.problem === ""

    // For the output in use
    readonly property bool on: root.available && root.isOn(root.current)
    readonly property string presetName: root.nameOf(root.current)

    property string error: ""
    property string message: ""

    property int holders: 0

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on) {
            root.error = root.message = "";
            root.check();
        }
    }

    function output(key: string): var {
        return root.outputs.find(o => o.key === key) ?? null;
    }

    function isOn(key: string): bool {
        return root.stored[key]?.on === true;
    }

    readonly property string levellerPackage: "swh-plugins"
    property bool levellerInstalled: false
    property bool levellerRefused: false
    readonly property bool levels: root.levellerInstalled && !root.levellerRefused
    // One that was evened keeps its filter, at rest, until the shell ends: taking it out would be heard
    property var filtered: []

    function activeKey(sink: string): string {
        return root.outputs.find(o => o.sink === sink && o.active)?.key ?? "";
    }

    function canEven(key: string): bool {
        return root.levels && root.output(key)?.able === true;
    }

    function isEvened(key: string): bool {
        return root.stored[key]?.even === true;
    }

    function setEvened(key: string, on: bool): void {
        if (!root.filtered.includes(key))
            root.filtered = [...root.filtered, key];
        root.change(key, { even: on });
    }

    function evenText(key: string): string {
        if (root.levellerRefused)
            return Tr.tr("It did not start; the sound goes on without it");
        if (root.missing === "" && root.looked && !root.levellerInstalled)
            return Tr.tr("Needs the package %1").arg(root.levellerPackage);
        return root.canEven(key) ? Tr.tr("Voices come up, explosions go down") : root.missing !== "" ? root.problem : root.output(key) ? Tr.tr("Not for this device: its channels have no names") : "";
    }

    function heardGains(key: string): var {
        return root.isOn(key) ? root.gains(key) : Sums.flat();
    }

    function hasLeveller(key: string): bool {
        return root.levels && (root.isEvened(key) || root.filtered.includes(key));
    }

    function heardEvened(key: string): var {
        return root.hasLeveller(key) ? root.isEvened(key) : null;
    }

    function gains(key: string): var {
        return root.stored[key]?.gains ?? Sums.flat();
    }

    // "" once a band was moved by hand
    function preset(key: string): string {
        return root.stored[key]?.preset ?? "flat";
    }

    function nameOf(key: string): string {
        return root.presets.find(p => p.id === root.preset(key))?.name ?? Tr.tr("Custom");
    }

    function lowering(key: string): real {
        return Sums.lowering(root.gains(key));
    }

    function change(key: string, part: var): void {
        if (key === "")
            return;
        root.error = root.message = "";
        kept.change({ outputs: Object.assign({}, root.stored, {
                [key]: Object.assign({ on: false, even: false, preset: "flat", gains: Sums.flat() }, root.stored[key], part)
            }) });
        sender.restart();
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
        kept.change({ own: [...root.own.filter(p => p.name !== clean), { name: clean, gains: values }].slice(-50) });
        return true;
    }

    function save(key: string, name: string): bool {
        if (!root.put(name, root.gains(key)))
            return false;
        root.change(key, { preset: `own:${Sums.cleanName(name)}` });
        return true;
    }

    function remove(id: string): void {
        // Where it is in use it stays as it sounds
        const outputs = root.each(root.stored, e => e.preset === id ? Object.assign({}, e, { preset: "" }) : e);
        kept.change({ outputs, own: root.own.filter(p => `own:${p.name}` !== id) });
    }

    // A file for somebody else, in Documents. Never over another file
    function share(key: string): void {
        const name = root.nameOf(key);
        root.error = root.message = "";
        shell.call(["-c", `dir=$(xdg-user-dir DOCUMENTS 2>/dev/null); [ -d "$dir" ] || dir=$HOME; set -C
            n=; while [ -e "$dir/$1$n.muda-eq.json" ]; do n=$((n + 1)); done
            printf '%s\\n' "$2" >"$dir/$1$n.muda-eq.json" && printf '%s\\n' "$dir/$1$n.muda-eq.json"`, "sh", name.replace(/[\/\\]/g, "-").replace(/^[.-]+/, "") || "preset", JSON.stringify({
                kind: "muda equaliser",
                version: 1,
                name: name,
                bands: Sums.bands,
                gains: root.gains(key)
            }, null, 2)], said => {
            if (said.ok)
                root.message = Tr.tr("Saved as %1").arg(said.text);
            else
                root.error = Tr.tr("The file could not be written");
        }, null);
    }

    function load(key: string): void {
        FilePick.ask(Tr.tr("Choose an equaliser preset"), ["*.json"], path => {
            root.error = root.message = "";
            shell.call(["-c", 'exec head -c 20000 -- "$1"', "sh", path], said => {
                const read = Json.read(said.text, null);
                if (read?.kind === "muda equaliser" && root.put(read.name, read.gains))
                    root.pick(key, `own:${Sums.cleanName(read.name)}`);
                else
                    root.error = Tr.tr("This file is no equaliser preset");
            }, null);
        });
    }

    // Kept settings

    Kept {
        id: kept

        name: "equaliser"
        folder: Paths.state
        standards: ({ outputs: {}, own: [] })
    }

    readonly property var own: kept.values.own.map(p => ({ name: Sums.cleanName(p?.name), gains: Sums.clean(p?.gains) })).filter(p => p.name !== "" && p.gains)
    readonly property var stored: root.each(kept.values.outputs, e => ({ on: e?.on === true, even: e?.even === true, preset: String(e?.preset ?? ""), gains: Sums.clean(e?.gains) ?? Sums.flat() }))

    readonly property bool wanted: root.holders > 0 || Object.values(root.stored).some(e => e.on || e.even)

    function check(): void {
        shell.call(["-c", `for p in pipewire pw-cli pactl setpriv; do command -v $p >/dev/null || { echo "missing $p"; exit; }; done
            [ -e /usr/lib/ladspa/sc4_1882.so ] && [ -e /usr/lib/ladspa/fast_lookahead_limiter_1913.so ] && echo levels`], said => {
            root.missing = said.text.startsWith("missing ") ? said.text.slice(8).trim() : "";
            root.levellerInstalled = said.text.trim() === "levels";
            root.checked = true;
        }, null);
    }

    onWantedChanged: {
        if (root.wanted)
            root.check();
    }

    HelperProcess {
        id: shell

        script: "sh"
        text: true
    }

    // The filters. The text of a new one has the bands as they are at its start; after that they are sent

    readonly property var running: root.outputs.filter(o => root.checked && root.missing === "" && o.active && o.able && (root.isOn(o.key) || root.hasLeveller(o.key)))

    onFiltersChanged: sender.restart()
    onRunningChanged: sender.restart()

    Instantiator {
        model: ScriptModel {
            values: root.running.map(o => `${o.sink}\n${o.map}\n${root.hasLeveller(o.key)}`)
        }

        delegate: FilterProgram {
            id: filter

            required property string modelData
            readonly property var parts: modelData.split("\n")
            readonly property string key: root.running.find(o => o.sink === parts[0])?.key ?? ""
            property int refusals: 0
            readonly property bool stands: root.filters.some(f => f.name === `muda-eq.${parts[0]}`)

            folder: "muda-eq"
            subject: parts[0]
            module: Sums.config(parts[0], parts[1], root.heardGains(key), root.heardEvened(key))
            onStandsChanged: {
                if (stands)
                    refusals = -1;
            }
            onExited: { // qmllint disable signal-handler-parameters
                const neverStoodTwice = ++filter.refusals >= 2;
                if (neverStoodTwice && parts[2] === "true")
                    root.levellerRefused = true;
            }
            onGaveUp: root.error = Tr.tr("The equaliser stopped; the sound goes on without it")
        }
    }

    Timer {
        id: sender

        interval: 60
        onTriggered: {
            for (const o of root.running) {
                const filter = root.filters.find(f => f.name === `muda-eq.${o.sink}`);
                if (filter)
                    Quickshell.execDetached(["pw-cli", "set-param", String(filter.id), "Props", Sums.params(o.map, root.heardGains(o.key), root.heardEvened(o.key))]);
            }
        }
    }
}
