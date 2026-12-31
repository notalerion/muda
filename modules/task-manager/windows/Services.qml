// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Table {
    id: root

    readonly property var monitor: ui?.monitor ?? null

    columns: monitor ? [
        { title: monitor.tr("Name"), width: Math.min(280, width * 0.36) },
        { title: monitor.tr("Description"), width: Math.max(120, width - Math.min(280, width * 0.36) - 204) },
        { title: monitor.tr("Status"), width: 100 },
        { title: monitor.tr("Group"), width: 90 }
    ] : []
    rows: (monitor?.shownServices ?? []).map(s => ({
                key: monitor.serviceKey(s),
                cells: [monitor.shortName(s), s.about, monitor.serviceWord(s), s.user ? monitor.tr("You") : monitor.tr("System")]
            }))
    selected: monitor?.selectedService ?? ""
    empty: monitor?.nothingListed ?? ""
    onPicked: key => monitor.selectedService = key
}
