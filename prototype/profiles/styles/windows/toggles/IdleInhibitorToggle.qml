// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Keep awake")
    toggled: Boolean(root.services?.system?.idleInhibit ?? false)
    statusText: {
        const end = root.services?.power?.awakeUntil ?? 0;
        const left = root.services?.power?.awakeLeft ?? "";
        return root.toggled && end > 0 ? root.tr("Awake until %1").arg(new Date(end).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) + ` (${left})` : "";
    }
    hasMenu: typeof root.services?.power?.keepAwake === "function"
    icon: "drink-coffee"
    tooltipText: root.tr("Keep system awake")
    mainAction: () => {
        root.services?.system?.toggleIdleInhibit();
    }
}
