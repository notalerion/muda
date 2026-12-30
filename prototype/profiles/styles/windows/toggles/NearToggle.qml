// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var near: root.services?.near ?? null
    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Nearby sharing")
    icon: "share"
    available: Boolean(root.near) && !root.near.shut
    toggled: (root.near?.visible ?? "nobody") !== "nobody"
    statusText: root.near?.allUntil > 0 ? root.tr("All until %1").arg(new Date(root.near.allUntil).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) : ""
    mainAction: () => root.near?.setVisible(root.toggled ? "nobody" : "all")
}
