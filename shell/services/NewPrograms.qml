// SPDX-License-Identifier: GPL-3.0-or-later
// Which programs were installed in the last week and not opened yet, for the launcher of every style.
// New: looked at GNOME Shell and Plasma's Kickoff (marks by the age of the .desktop file, which is the day the package was built)
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Models
import qs.utils

Singleton {
    id: root

    readonly property int week: 7 * 24 * 3600 * 1000
    readonly property int oneGo: 10 * 60 * 1000
    readonly property int mostInOneGo: 12

    // { id: when it came }
    readonly property var fresh: root.only(store.values.came, id => clock.date.getTime() - store.values.came[id] < root.week)
    readonly property bool hasFresh: Object.keys(root.fresh).length > 0

    function has(id: string): bool {
        return root.fresh[id] !== undefined;
    }

    function opened(id: string): void {
        if (store.values.came[id] !== undefined)
            store.change({ came: root.only(store.values.came, other => other !== id) });
    }

    function table(ids: var, valueOf: var): var {
        return ids.reduce((all, id) => {
            all[id] = valueOf(id);
            return all;
        }, {});
    }

    function isPartOfAStyle(id: string): bool {
        return id.startsWith("muda-");
    }

    function only(from: var, fits: var): var {
        return root.table(Object.keys(from).filter(fits), id => from[id]);
    }

    function cameSince(known: var, before: var, here: var, now: real): var {
        if (Object.keys(known).length === 0)
            return {};
        const namesOfGone = new Set(Object.keys(known).filter(id => here[id] === undefined).map(id => known[id]));
        const isRenamed = id => namesOfGone.has(here[id]);
        const arrived = root.table(Object.keys(here).filter(id => known[id] === undefined), () => now);
        const came = root.only(Object.assign({}, before, arrived), id => !isRenamed(id));
        const inOneGo = Object.keys(came).filter(id => now - came[id] < root.oneGo);
        return root.only(came, id => now - came[id] < root.week && (inOneGo.length <= root.mostInOneGo || !inOneGo.includes(id)));
    }

    function look(): void {
        const here = {};
        for (const entry of ProgramFiles.list.filter(e => !root.isPartOfAStyle(e.id)))
            here[entry.id] = entry.name;
        if (!store.settled || Object.keys(here).length === 0)
            return;
        const { known, came } = store.values;
        const next = { known: Object.assign({}, known, here), came: root.cameSince(known, came, here, Date.now()) };
        if (JSON.stringify(next) !== JSON.stringify({ known, came }))
            store.change(next);
    }

    Kept {
        id: store

        name: "programs-seen"
        standards: ({ known: {}, came: {} })
        onSettledChanged: root.look()
    }

    Connections {
        target: ProgramFiles

        function onRevisionChanged(): void {
            root.look();
        }
    }

    Connections {
        target: root.hasFresh ? Hyprland : null

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "openwindow")
                root.opened(Starting.idOf(String(event.data).split(",")[2] ?? ""));
        }
    }

    SystemClock {
        id: clock

        enabled: Object.keys(store.values.came).length > 0
        precision: SystemClock.Hours
    }
}
