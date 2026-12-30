// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var sys: root.services?.system ?? null

    name: root.services?.i18n ? root.services.i18n.tr("Night light") : "Night light"
    icon: "weather-moon"
    available: Boolean(root.sys?.hasNightLight)
    toggled: Boolean(root.sys?.nightLight)
    mainAction: () => root.sys?.setNightLight(!root.toggled)
}
