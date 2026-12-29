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
    rows: (monitor?.services ?? []).filter(s => `${s.name} ${s.about}`.toLowerCase().includes(monitor.filter.toLowerCase())).map(s => ({
                key: `${s.user ? "user" : "system"}|${s.name}`,
                cells: [s.name.replace(/\.service$/, ""), s.about, s.state === "failed" ? monitor.tr("Failed") : s.sub === "running" ? monitor.tr("Running") : s.state === "active" ? monitor.tr("Done") : monitor.tr("Stopped"), s.user ? monitor.tr("You") : monitor.tr("System")]
            }))
    selected: monitor?.selectedService ?? ""
    empty: monitor?.tr("There are no services to show.") ?? ""
    onPicked: key => monitor.selectedService = key
}
