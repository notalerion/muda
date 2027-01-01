// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Listing {
    readonly property real nameWidth: Math.min(260, width * 0.4)

    columns: monitor ? [
        { id: "name", title: monitor.tr("Name"), width: nameWidth, sorts: true },
        { id: "state", title: monitor.tr("Status"), width: 100, sorts: true },
        { id: "cost", title: monitor.tr("Slows the start"), width: 120, sorts: true },
        { id: "group", title: monitor.tr("Added by"), width: 100, sorts: true },
        { id: "command", title: monitor.tr("Command"), width: Math.max(120, width - nameWidth - 334), sorts: true }
    ] : []
    entries: (monitor?.shownStartup ?? []).map(s => ({
                key: s.id,
                icon: monitor.startupPicture(s),
                order: { cost: monitor.costs.indexOf(s.cost) },
                cells: { name: s.name, state: monitor.startupWord(s), cost: monitor.costWord(s), group: s.own ? monitor.tr("You") : monitor.tr("System"), command: s.command }
            }))
}
