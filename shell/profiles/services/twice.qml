// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at GNOME Software and Plasma's Discover, which name the source in the store and not in the menu
// Programs that are here from two places: a word for each in the menu, and which one was used last.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    // [{ key, name, copies: [{ source, id, entries }] }] of `muda-store twice`
    property var programs: []
    // An exported entry of a Flatpak always starts with it; without one nothing can be here twice
    readonly property bool mayBe: ProgramFiles.list.some(e => String(e.execString).includes("flatpak run"))
    readonly property var programByEntry: root.table(root.flat(root.programs.map(p => root.entriesOf(p).map(entry => [entry, p]))))
    readonly property var wordByEntry: root.table(root.flat(root.programs.map(root.toldApart)))

    function table(pairs: var): var {
        return pairs.reduce((all, [key, value]) => {
            all[key] = value;
            return all;
        }, {});
    }

    function flat(lists: var): var {
        return [].concat(...lists);
    }

    function entriesOf(program: var): var {
        return root.flat(program.copies.map(c => c.entries));
    }

    // With the same id in both places the menu has only one entry, and nothing to tell apart
    function toldApart(program: var): var {
        const all = root.entriesOf(program);
        const alone = program.copies.map(c => ({ word: root.sourceWord(c.source), entries: c.entries.filter(e => all.indexOf(e) === all.lastIndexOf(e)) }));
        return alone.every(c => c.entries.length > 0) ? root.flat(alone.map(c => c.entries.map(e => [e, c.word]))) : [];
    }

    function sourceWord(source: string): string {
        return ({ system: Tr.tr("System"), flathub: "Flathub", aur: "AUR" })[source] ?? Tr.tr("Added by hand");
    }

    // The place an entry of the menu comes from, "" when there is only one of the program
    function wordOf(entry: string): string {
        return root.wordByEntry[entry] ?? "";
    }

    function markOf(program: var, copy: var): string {
        return `${copy.source}:${program.key}`;
    }

    // For the page of a program: [{ source, id, key, title, text }], [] when there is only one
    function copiesOf(entry: string): var {
        const program = root.programByEntry[entry];
        if (!program)
            return [];
        const times = program.copies.map(c => used.values.used[root.markOf(program, c)] ?? 0);
        const last = Math.max(...times);
        return program.copies.map((c, i) => ({
                source: c.source,
                id: c.id,
                key: program.key,
                title: root.sourceWord(c.source),
                text: [c.entries.includes(entry) && root.wordOf(entry) !== "" ? Tr.tr("This one") : "", root.useText(times[i], last)].filter(Boolean).join(" · ")
            }));
    }

    function useText(time: real, last: real): string {
        if (time === 0)
            return Tr.tr("Not opened yet since both are here");
        const day = new Date(time).toLocaleDateString(Tr.locale, Locale.ShortFormat);
        return time === last ? Tr.tr("Used last, on %1").arg(day) : Tr.tr("Opened on %1").arg(day);
    }

    // The Store asks before anything goes
    function remove(copy: var): void {
        Quickshell.execDetached([`${Paths.modules}/store/open`, `copy:${copy.source}:${copy.id}:${copy.key}`]);
    }

    function look(): void {
        if (!root.mayBe)
            root.programs = [];
        else
            store.call(["twice", Qt.locale().name], said => root.programs = said.ok ? said.programs : root.programs, null);
    }

    Component.onCompleted: root.look()

    Connections {
        target: ProgramFiles

        function onRevisionChanged(): void {
            root.look();
        }
    }

    HelperProcess {
        id: store

        script: `${Paths.modules}/../build/plugins/muda-store`
        latest: true
        repeats: true
    }

    // --- Which one was used last ---

    property var seen: new Set()

    function lookAtWindows(): void {
        const open = Hypr.windowFacts;
        const fresh = Object.keys(open).filter(address => !root.seen.has(address) && open[address].ipc?.class && open[address].ipc.pid > 0);
        root.seen = new Set([...root.seen, ...fresh].filter(address => open[address] !== undefined));
        const marks = fresh.map(address => root.copyBehind(open[address].ipc)).filter(Boolean);
        if (marks.length > 0)
            used.change({ used: Object.assign({}, used.values.used, root.table(marks.map(mark => [mark, Date.now()]))) });
    }

    // Both copies can give their windows the same class: only the process says which one it is
    function copyBehind(window: var): string {
        const program = root.programByEntry[Starting.idOf(String(window.class))];
        if (!program)
            return "";
        group.path = `/proc/${Math.floor(window.pid)}/cgroup`;
        const flatpak = root.flatpakIn(group.text());
        const copy = program.copies.find(c => flatpak === "" ? c.source !== "flathub" : c.source === "flathub" && c.id === flatpak);
        return copy ? root.markOf(program, copy) : "";
    }

    // app-flatpak-ID-NUMBER.scope, https://github.com/flatpak/flatpak/blob/main/common/flatpak-run.c
    function flatpakIn(cgroup: string): string {
        return (/app-flatpak-(.+)-\d+\.scope/.exec(cgroup)?.[1] ?? "").replace(/\\x2d/g, "-");
    }

    onProgramsChanged: {
        root.seen = new Set();
        root.lookAtWindows();
    }

    Connections {
        target: root.programs.length > 0 ? Hypr : null

        function onWindowFactsChanged(): void {
            root.lookAtWindows();
        }
    }

    FileView {
        id: group

        blockLoading: true
        printErrors: false
    }

    Kept {
        id: used

        name: "programs-twice"
        standards: ({ used: {} })
    }
}
