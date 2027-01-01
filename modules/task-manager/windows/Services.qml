// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Listing {
    readonly property real nameWidth: Math.min(280, width * 0.36)

    columns: monitor ? [
        { id: "name", title: monitor.tr("Name"), width: nameWidth, sorts: true },
        { id: "about", title: monitor.tr("Description"), width: Math.max(120, width - nameWidth - 204), sorts: true },
        { id: "state", title: monitor.tr("Status"), width: 100, sorts: true },
        { id: "group", title: monitor.tr("Group"), width: 90, sorts: true }
    ] : []
    entries: (monitor?.shownServices ?? []).map(s => ({
                key: monitor.serviceKey(s),
                cells: { name: monitor.shortName(s), about: s.about, state: monitor.serviceWord(s), group: s.user ? monitor.tr("You") : monitor.tr("System") }
            }))
}
