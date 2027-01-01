// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the window of czkawka (Krokiet) and at "Duplicates" of Photos on macOS
// Files that are there twice (same.py), only when a page asks: open() when it opens, leave() when it closes.
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    // shown(text), size(bytes) of the storage service
    required property var words

    // [{ kind, path }]
    property var folders: []
    property var kinds: ["pictures", "downloads", "documents", "videos", "music", "desktop"]
    property bool here: false
    property real weight: 0
    property real fetched: -1
    property bool looked: false
    // [{ id, size, files: [{ path, name, folder, changed, id }], more }], what takes most first, in each the oldest file first
    property var groups: []
    property int more: 0
    property var ticked: []
    property string kept: ""
    property var stayed: []
    property real movedSize: 0
    property string error: ""

    readonly property bool seeking: finder.busy
    readonly property bool moving: mover.busy
    readonly property bool idle: !root.seeking && !root.moving
    readonly property bool placed: root.folders.some(f => root.kinds.includes(f.kind))
    readonly property bool canSeek: root.idle && root.placed
    readonly property var going: [].concat(...root.groups.map(g => {
        const stays = g.files.find(f => !root.ticked.includes(f.path));
        return stays ? g.files.filter(f => root.ticked.includes(f.path)).map(f => ({ path: f.path, id: f.id, stays: stays.path, staysId: stays.id, size: g.size })) : [];
    }))
    readonly property real goingSize: root.sizeOf(root.going)
    readonly property real twiceSize: root.groups.reduce((sum, g) => sum + g.size * (g.files.length + g.more - 1), 0)
    // What is kept in each group: "" by hand, "oldest", or a folder
    readonly property var ways: [
        { text: Tr.tr("Choose by hand"), value: "" },
        { text: Tr.tr("Keep the oldest"), value: "oldest" },
        ...root.busiestFolders().map(folder => ({ text: Tr.tr("Keep the one in %1").arg(root.place(folder)), value: folder }))
    ]

    readonly property string seekText: {
        if (root.fetched >= 0)
            return Tr.tr("Fetching the program that searches: %1 %").arg(Math.round(root.fetched * 100));
        if (root.seeking)
            return Tr.tr("Comparing your files. This can take some minutes");
        if (root.groups.length > 0)
            return [
                Tr.trN("%n file is there more than once", "%n files are there more than once", root.groups.length + root.more),
                Tr.tr("up to %1 could be free").arg(root.words.size(root.twiceSize)),
                root.more > 0 ? Tr.tr("only those that take most are shown") : ""
            ].filter(Boolean).join("  ·  ");
        if (root.folders.length > 0 && !root.placed)
            return Tr.tr("Choose a folder to look in");
        return root.looked ? Tr.tr("No file of 100 KB or more is there twice") : root.here ? "" : Tr.tr("The first time a free program is fetched for it, czkawka, %1").arg(root.words.size(root.weight));
    }
    readonly property string leftOutText: Tr.tr("Hidden folders, programs, games and projects are left out")
    readonly property string question: [
        Tr.trN("%n file goes into the bin", "%n files go into the bin", root.going.length) + `: ${root.words.size(root.goingSize)}.`,
        Tr.tr("One of each stays. Each file is compared once more before it goes."),
        Tr.tr("The room is free only when the bin is emptied.")
    ].join(" ")
    readonly property string movedText: root.movedSize > 0 ? Tr.tr("%1 went into the bin. The room is free when the bin is emptied").arg(root.words.size(root.movedSize)) : ""
    readonly property string stayedText: root.stayed.slice(0, 5).map(s => `${root.words.shown(s.kept.slice(s.kept.lastIndexOf("/") + 1))}: ${root.reason(s)}`).concat(root.stayed.length > 5 ? [Tr.trN("%n more stayed", "%n more stayed", root.stayed.length - 5)] : []).join("\n")

    function reason(answer: var): string {
        const why = ({
                link: Tr.tr("is the same file under two names, it takes no room of its own"),
                differs: Tr.tr("is no longer equal, it stays"),
                changed: Tr.tr("was changed or moved since the search, it stays"),
                bin: Tr.tr("there is no bin where it lies, it was not deleted")
            })[answer.why];
        return answer.why === "bin" && answer.said ? `${why} (${root.words.shown(answer.said)})` : why;
    }

    function sizeOf(rows: var): real {
        return rows.reduce((sum, r) => sum + r.size, 0);
    }

    function place(folder: string): string {
        return root.words.shown(Paths.shortenHome(folder));
    }

    function about(file: var): string {
        return `${new Date(file.changed * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat)}  ·  ${root.place(file.folder)}`;
    }

    function pictureOf(file: var): string {
        return /\.(jpe?g|png|webp|gif|bmp)$/i.test(file.name) ? Paths.address(file.path) : "";
    }

    function titleOf(group: var): string {
        return Tr.tr("%1 times, %2 each").arg(group.files.length + group.more).arg(root.words.size(group.size)) + (group.more > 0 ? `  ·  ${Tr.trN("%n of them is not shown", "%n of them are not shown", group.more)}` : "");
    }

    function busiestFolders(): list<string> {
        const times = {};
        for (const group of root.groups)
            for (const folder of new Set(group.files.map(f => f.folder)))
                times[folder] = (times[folder] ?? 0) + 1;
        return Object.keys(times).sort((a, b) => times[b] - times[a]).slice(0, 8);
    }

    function open(): void {
        root.error = "";
        teller.call(["state"], said => {
            root.error = said.error ?? "";
            if (!said.ok)
                return;
            root.folders = said.folders;
            root.here = said.here;
            root.weight = said.size;
        }, null);
    }

    // What goes into the bin goes on: each file by itself, and the page may be opened again
    function leave(): void {
        root.stop();
        if (root.moving)
            return;
        root.forget();
        root.looked = false;
    }

    function forget(): void {
        root.groups = [];
        root.more = 0;
        root.ticked = [];
        root.kept = "";
        root.stayed = [];
        root.movedSize = 0;
        root.error = "";
    }

    function stop(): void {
        finder.stop();
        root.fetched = -1;
    }

    function lookIn(kind: string, on: bool): void {
        const others = root.kinds.filter(k => k !== kind);
        root.kinds = on ? [...others, kind] : others;
    }

    function seek(): void {
        if (!root.canSeek)
            return;
        root.forget();
        root.looked = false;
        finder.call(["find", ...root.folders.map(f => f.kind).filter(k => root.kinds.includes(k))], said => {
            root.fetched = -1;
            root.error = said.error ?? "";
            root.looked = said.ok;
            root.groups = said.groups ?? [];
            root.more = said.more ?? 0;
        }, said => {
            if (said.looking)
                root.here = true;
            root.fetched = said.fetched ?? -1;
        });
    }

    // The last one of a group cannot be ticked
    function mayGo(group: var, path: string): bool {
        return root.idle && (root.ticked.includes(path) || group.files.some(f => f.path !== path && !root.ticked.includes(f.path)));
    }

    function tick(group: var, path: string, on: bool): void {
        if (!root.mayGo(group, path))
            return;
        const others = root.ticked.filter(p => p !== path);
        root.ticked = on ? [...others, path] : others;
        root.kept = "";
    }

    function keep(way: string): void {
        if (!root.idle)
            return;
        root.kept = way;
        root.ticked = way === "" ? [] : [].concat(...root.groups.map(g => {
            const stays = way === "oldest" ? g.files[0] : g.files.find(f => f.folder === way);
            return stays ? g.files.filter(f => f !== stays).map(f => f.path) : [];
        }));
    }

    function moveTicked(): void {
        if (!root.idle || root.going.length === 0)
            return;
        const asked = root.going;
        const moved = [];
        root.error = "";
        root.stayed = [];
        mover.call(["to-bin"], said => {
            root.error = said.error ?? "";
            root.movedSize += root.sizeOf(asked.filter(r => moved.includes(r.path)));
            root.groups = root.groups.map(g => Object.assign({}, g, { files: g.files.filter(f => !moved.includes(f.path)) })).filter(g => g.files.length > 1);
            root.ticked = [];
            root.kept = "";
        }, said => {
            if (said.moved)
                moved.push(said.moved);
            else if (said.kept)
                root.stayed = [...root.stayed, said];
        }, JSON.stringify(asked));
    }

    HelperProcess {
        id: teller

        script: "same.py"
    }

    HelperProcess {
        id: finder

        script: "same.py"
    }

    HelperProcess {
        id: mover

        script: "same.py"
    }
}
