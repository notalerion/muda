// SPDX-License-Identifier: GPL-3.0-or-later
// What takes the space, and cleaning what the user ticked (storage.py). Only when a page asks.
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.pieces
import qs.utils

Scope {
    id: root

    readonly property alias same: sameFiles

    property real total: 0
    property real free: 0
    // [{ kind, size, path }], largest first. kind: documents, pictures, music, videos, downloads, desktop, temporary, bin, apps, other
    property var parts: []
    readonly property bool measuring: usage.busy
    // { items: [{ id, size, safe }], bin, binSize, bins, binToken, packages, canClean }
    property var temporary: null
    property var whereBins: () => ""
    readonly property real binTotal: root.sizeOf(root.temporary?.bins ?? [])
    readonly property string binWhere: root.whereBins(root.temporary?.bins ?? [])
    readonly property bool cleaning: helper.running === "clean" || helper.running === "clean-packages" || helper.running === "empty-bin"
    readonly property bool binSeen: !root.cleaning && !root.moving && helper.running !== "temporary" && (root.temporary?.bin ?? 0) > 0
    property string error: ""
    property real freed: 0

    // The largest files and folders of one kind of `parts`, for a page of their own: seek(kind) when it opens, leave() when it closes
    property string kind: "other"
    readonly property string folder: root.parts.find(p => p.kind === root.kind)?.path ?? ""
    // [{ path, name, folder, id, size, changed, kept, open }], largest first
    property var largest: []
    property int smaller: 0
    property real counted: 0
    readonly property bool seeking: finder.busy
    readonly property bool moving: helper.running === "to-bin"
    property var ticked: []
    readonly property var tickedRows: root.largest.filter(r => r.kept === "" && root.ticked.includes(r.path))
    readonly property real tickedSize: root.sizeOf(root.tickedRows)
    property real movedSize: 0

    readonly property string seekText: root.seeking ? Tr.tr("Still looking: %1 counted").arg(root.size(root.counted)) : root.largest.length === 0 ? Tr.tr("Nothing large is here") : root.smaller > 0 ? Tr.trN("%n smaller one is not shown", "%n smaller ones are not shown", root.smaller) : ""
    readonly property string binQuestion: {
        const open = root.tickedRows.filter(r => r.open !== "").length;
        return [
            Tr.trN("%n file or folder goes into the bin", "%n files and folders go into the bin", root.tickedRows.length) + `: ${root.size(root.tickedSize)}.`,
            Tr.tr("The room is free only when the bin is emptied."),
            open > 0 ? Tr.trN("%n of them is open in a program now.", "%n of them are open in a program now.", open) : ""
        ].filter(Boolean).join(" ");
    }
    readonly property string movedText: root.movedSize > 0 ? Tr.tr("%1 went into the bin. The room is free when the bin is emptied").arg(root.size(root.movedSize)) : ""

    function sizeOf(rows: var): real {
        return rows.reduce((sum, r) => sum + r.size, 0);
    }

    function seek(kind: string): void {
        finder.stop();
        root.kind = kind;
        root.largest = [];
        root.ticked = [];
        root.smaller = 0;
        root.counted = 0;
        root.movedSize = 0;
        root.look();
        finder.call(["largest", kind], root.complain, said => {
            if (!said.rows)
                return;
            root.largest = said.rows;
            root.smaller = said.more;
            root.counted = said.size;
        });
    }

    function leave(): void {
        finder.stop();
    }

    function tick(path: string, on: bool): void {
        const others = root.ticked.filter(p => p !== path);
        root.ticked = on ? [...others, path] : others;
    }

    function moveTicked(): void {
        if (root.seeking || root.moving || root.tickedRows.length === 0)
            return;
        root.error = "";
        const asked = root.tickedRows.map(r => ({ path: r.path, id: r.id }));
        helper.call(["to-bin"], said => {
            const moved = root.largest.filter(r => said.moved?.includes(r.path));
            root.largest = root.largest.filter(r => !moved.includes(r));
            root.ticked = [];
            root.movedSize += root.sizeOf(moved);
            root.error = root.shown(said.error ?? "");
            root.read();
        }, null, JSON.stringify(asked));
    }

    // Letters that turn or break a line would let a name look like another one
    function shown(text: string): string {
        return text.replace(/[\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, "\ufffd");
    }

    function nameOf(row: var): string {
        return root.shown(row.name);
    }

    function about(row: var): string {
        const place = Paths.shortenHome(row.path.slice(0, row.path.lastIndexOf("/")) || "/");
        const changed = new Date(row.changed * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat);
        const kept = ({
                hidden: Tr.tr("belongs to a program"),
                steam: Tr.tr("belongs to Steam: remove it there"),
                machine: Tr.tr("belongs to a virtual machine"),
                name: Tr.tr("its name cannot be read: move it in the file manager")
            })[row.kept] ?? "";
        const open = row.open === "" ? "" : Tr.tr("open in %1").arg(root.shown(row.open));
        return [kept, open, changed, root.shown(place)].filter(Boolean).join("  ·  ");
    }

    function measure(): void {
        if (usage.busy)
            return;
        root.parts = [];
        usage.call(["usage"], root.complain, said => {
            if (said.total !== undefined) {
                root.total = said.total;
                root.free = said.free;
            } else if (said.kind) {
                root.parts = [...root.parts, said].sort((a, b) => b.size - a.size);
            }
        });
    }

    function complain(said: var): void {
        root.error = said.error || root.error;
    }

    // The page was closed
    function rest(): void {
        usage.stop();
    }

    function look(): void {
        root.error = "";
        root.read();
    }

    function read(): void {
        helper.call(["temporary"], said => {
            root.complain(said);
            if (!said.ok)
                return;
            root.temporary = said;
            root.total = said.total;
            root.free = said.free;
            root.parts = root.parts.map(p => p.kind === "bin" ? Object.assign({}, p, { size: said.binSize }) : p).sort((a, b) => b.size - a.size);
        }, null);
    }

    function clean(ids: var): void {
        root.error = "";
        helper.call(["clean", ...ids], said => {
            root.error = said.error ? `${Tr.tr("Not everything could be removed")}: ${said.error}` : "";
            root.freed = said.freed ?? 0;
            root.read();
        }, null);
    }

    // token: the binToken of when the person was asked
    function emptyBin(token: string): void {
        root.error = "";
        helper.call(["empty-bin", token], said => {
            root.error = said.error ?? "";
            if (said.ok)
                root.movedSize = 0;
            root.read();
        }, null);
    }

    // The system's own tool; the password is asked by the desktop's prompt
    function cleanPackages(): void {
        root.error = "";
        helper.call(["clean-packages"], said => {
            root.error = said.error ?? "";
            root.read();
        }, null);
    }

    function size(bytes: real): string {
        return Size.words(bytes);
    }

    SameFiles {
        id: sameFiles

        words: root
    }

    HelperProcess {
        id: helper

        script: "storage.py"
    }

    HelperProcess {
        id: finder

        script: "storage.py"
    }

    HelperProcess {
        id: usage

        script: "storage.py"
    }
}
