// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var power: root.services?.power ?? null

    name: root.services?.i18n ? root.services.i18n.tr("Energy saver") : "Energy saver"
    icon: "battery-saver"
    available: Boolean(root.power?.hasProfiles)
    toggled: root.available && String(root.power.profile) === "power-saver"
    mainAction: () => root.power?.setProfile(root.toggled ? "balanced" : "power-saver")
}
