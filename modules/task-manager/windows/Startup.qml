// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell

Table {
    id: root

    readonly property var monitor: ui?.monitor ?? null

    columns: monitor ? [
        { title: monitor.tr("Name"), width: Math.min(260, width * 0.4) },
        { title: monitor.tr("Status"), width: 100 },
        { title: monitor.tr("Added by"), width: 100 },
        { title: monitor.tr("Command"), width: Math.max(120, width - Math.min(260, width * 0.4) - 214) }
    ] : []
    rows: (monitor?.shownStartup ?? []).map(s => ({
                key: s.id,
                icon: monitor.startupPicture(s),
                cells: [s.name, monitor.startupWord(s), s.own ? monitor.tr("You") : monitor.tr("System"), s.command]
            }))
    selected: monitor?.selectedStartup ?? ""
    empty: monitor?.nothingListed ?? ""
    onPicked: key => monitor.selectedStartup = key
}
