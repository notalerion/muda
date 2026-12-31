// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ScriptModel of Quickshell 0.3.2, which with new objects for known keys writes over rows by their place; repaired there in d7ee6d125c, after 0.3.2
// Rows known by a key (objectProp). First the known objects take their new places, then each row gets its new content.
import Quickshell

ScriptModel {
    id: root

    property var rows: []
    property var placed: []
    property bool placing: false
    property bool changed: false

    function known(): var {
        const known = new Map();
        for (const row of root.placed.filter(r => r)) {
            const key = row[root.objectProp];
            known.has(key) ? known.get(key).push(row) : known.set(key, [row]);
        }
        return known;
    }

    function place(): void {
        const known = root.known();
        const rows = Array.from(root.rows ?? []);
        root.values = rows.map(r => known.get(r[root.objectProp])?.shift() ?? r);
        root.placed = rows;
        root.values = rows;
    }

    onRowsChanged: {
        root.changed = true;
        if (root.placing)
            return;
        root.placing = true;
        while (root.changed) {
            root.changed = false;
            root.place();
        }
        root.placing = false;
    }
}
