// SPDX-License-Identifier: GPL-3.0-or-later
// Deleted files on the drives that are plugged in: how many, on which, and the question when they fill one or it is taken out.
// New: looked at Dolphin and gvfs, neither says on which drive deleted files lie
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.pieces
import qs.utils

Scope {
    id: root

    // [{ place, count, full }]: only drives with deleted files, told by plugins/muda-core/src/watch.rs
    property var drives: []
    // Those of services.devices
    property var plugged: []
    property var titleOf: (volume, drive) => volume.label
    readonly property int count: root.drives.reduce((sum, d) => sum + d.count, 0)

    readonly property real least: 1e8
    readonly property real leastAtEject: 1e9
    property var places: []
    property var toldFull: []
    property var toldAtEject: []

    function nameOf(place: string): string {
        for (const drive of root.plugged) {
            const volume = drive.volumes.find(v => v.mount === place);
            if (volume)
                return root.titleOf(volume, drive);
        }
        return place.split("/").pop() || Tr.tr("the disk of this computer");
    }

    // bins: [{ place, count }] as muda-core says them, "" is the one at home
    function where(bins: var): string {
        const away = (bins ?? []).filter(b => b.place !== "");
        const all = (bins ?? []).reduce((sum, b) => sum + b.count, 0);
        if (all === 1 && away.length === 1)
            return Tr.tr("It is on %1.").arg(root.nameOf(away[0].place));
        return away.map(b => Tr.trN("%n of them is on %1.", "%n of them are on %1.", b.count).arg(root.nameOf(b.place))).join(" ");
    }

    onDrivesChanged: {
        const now = root.drives.map(d => d.place);
        root.places.filter(p => !now.includes(p)).forEach(p => notices.takeBack(p));
        root.places = now;
        const full = root.drives.filter(d => d.full).map(d => d.place);
        const fresh = full.filter(p => !root.toldFull.includes(p));
        root.toldFull = full;
        fresh.forEach(p => root.sayFull(p));
    }

    onPluggedChanged: root.toldAtEject = root.toldAtEject.filter(id => root.plugged.some(d => d.id === id))

    function sayFull(place: string): void {
        measurer.call(["bins", "measure", place], said => {
            if (!said.ok || said.size < root.least)
                return;
            root.tell(place, Tr.tr("%1 is almost full").arg(root.nameOf(place)), said, [["empty", Tr.tr("Empty")]], "", key => {
                if (key === "empty")
                    root.empty(place, said.token, () => {}, () => root.sayFull(place));
            });
        }, null);
    }

    // True: go() is called later, or never when the person leaves the question alone. Asked once for each time a drive is plugged in
    function asksBeforeEject(drive: var, go: var): bool {
        const volume = drive.volumes.find(v => v.mount !== "" && root.places.includes(v.mount));
        if (!volume || root.toldAtEject.includes(drive.id))
            return false;
        root.toldAtEject = [...root.toldAtEject, drive.id];
        root.askBeforeEject(volume, go);
        return true;
    }

    function askBeforeEject(volume: var, go: var): void {
        const place = volume.mount;
        measurer.call(["bins", "measure", place], said => {
            if (!said.ok || said.size < Math.max(root.least, Math.min(root.leastAtEject, volume.size / 20)))
                return go();
            const buttons = [["empty", Tr.tr("Empty and eject")], ["eject", Tr.tr("Eject")]];
            root.tell(place, Tr.tr("%1 is not ejected yet").arg(root.nameOf(place)), said, buttons, Tr.tr("Eject leaves them on it."), key => {
                if (key === "empty")
                    root.empty(place, said.token, go, () => root.askBeforeEject(volume, go));
                else if (key === "eject")
                    go();
            });
        }, null);
    }

    function tell(place: string, title: string, said: var, buttons: var, more: string, pressed: var): void {
        const what = Tr.trN("%n deleted item still takes %1 on it.", "%n deleted items still take %1 on it.", said.count).arg(Size.words(said.size));
        notices.takeBack(place);
        notices.tell(title, [what, Tr.tr("Empty deletes them for good."), more].filter(Boolean).join(" "), "user-trash-full", {
            about: place,
            options: ["-t", "30000"],
            buttons,
            pressed
        });
    }

    function empty(place: string, token: string, done: var, again: var): void {
        const name = root.nameOf(place);
        emptier.call(["bins", "empty", token, place], said => {
            if (said.ok)
                done();
            else if (said.askAgain)
                again();
            else
                notices.tell(Tr.tr("Not everything on %1 could be deleted").arg(name), said.left ? Tr.trN("%n item is still there.", "%n items are still there.", said.left) : said.error ?? "", "dialog-warning");
        }, null);
    }

    Notices {
        id: notices

        app: Tr.tr("Recycle Bin")
    }

    HelperProcess {
        id: measurer

        script: `file://${Paths.core}`
        repeats: true
        limit: 10
    }

    HelperProcess {
        id: emptier

        script: measurer.script
        repeats: true
    }
}
