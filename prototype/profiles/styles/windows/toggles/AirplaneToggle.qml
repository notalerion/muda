// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var net: root.services?.network ?? null

    name: root.services?.i18n ? root.services.i18n.tr("Airplane mode") : "Airplane mode"
    statusText: root.name
    tooltipText: root.name
    icon: "airplane"
    toggled: Boolean(root.net?.airplane)
    mainAction: () => {
        root.net?.setAirplane(!root.toggled);
    }
}
