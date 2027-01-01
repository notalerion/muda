// SPDX-License-Identifier: GPL-3.0-or-later
// Startup apps and services: a table that sorts by itself. entries: { key, icon, cells: { column: text }, order: { column: number } }
import QtQuick
import "../kit" as Kit
import "parts" as Parts

Parts.Table {
    id: root

    readonly property var monitor: ui?.monitor ?? null
    property var entries: []
    readonly property var byKey: entries.reduce((all, e) => Object.assign(all, { [e.key]: e }), {})

    function sort(column: string): void {
        root.descending = root.sortBy === column && !root.descending;
        root.sortBy = column;
    }

    sortBy: "name"
    selected: monitor?.listed ?? ""
    nameOf: key => root.byKey[key]?.cells.name ?? ""
    cell: (key, column) => {
        const entry = root.byKey[key];
        return { text: entry?.cells[column] ?? "", picture: column === "name" ? entry?.icon : undefined };
    }
    rows: {
        const sign = root.descending ? -1 : 1, by = root.sortBy;
        const byName = (a, b) => a.cells.name.localeCompare(b.cells.name);
        return [...root.entries].sort((a, b) => sign * ((a.order?.[by] ?? 0) - (b.order?.[by] ?? 0) || String(a.cells[by]).localeCompare(String(b.cells[by]))) || byName(a, b)).map(e => e.key);
    }
    onSorted: column => root.sort(column)
    onPicked: key => root.monitor.choose(key)
    onMoved: step => {
        const next = root.rows[Math.max(0, Math.min(root.rows.length - 1, root.rows.indexOf(root.selected) + step))];
        if (next)
            root.monitor.choose(next);
    }

    Kit.Words {
        anchors.centerIn: parent
        visible: root.rows.length === 0
        ui: root.ui
        size: 14
        color: root.ui?.dim ?? "white"
        text: root.monitor?.nothingListed ?? ""
    }
}
