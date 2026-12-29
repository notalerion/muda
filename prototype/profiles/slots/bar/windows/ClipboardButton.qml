// SPDX-License-Identifier: GPL-3.0-or-later
// Click: the clipboard history (Win + V), above the button. Right click: clear or pause it
pragma ComponentBehavior: Bound

import QtQuick

BarIconButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property string openSlot: ""

    readonly property var past: root.services.clipboard

    iconName: "clipboard"
    iconMonochrome: true
    iconGenuine: true
    opacity: root.past.paused ? 0.6 : 1
    checked: root.openSlot === "clipboard"
    tooltipText: root.services.i18n.tr(root.past.paused ? "Clipboard history (paused)" : "Clipboard history")

    onClicked: {
        root.past.place = { x: root.mapToItem(null, root.width / 2, 0).x, y: 0, side: root.barAtBottom ? "bottom" : "top", menu: false };
        root.bus.toggle("clipboard", root.screenName);
    }
    altAction: () => menu.toggle()

    BarMenu {
        id: menu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: [
            {
                text: root.services.i18n.tr("Clear all"),
                children: [
                    { type: "header", text: root.services.i18n.tr("Clear everything that is not pinned?") },
                    { text: root.services.i18n.tr("Clear all"), action: () => root.past.clear() },
                    { text: root.services.i18n.tr("Cancel") }
                ]
            },
            {
                text: root.services.i18n.tr(root.past.paused ? "Resume history" : "Pause history"),
                action: () => root.past.paused = !root.past.paused
            }
        ]
    }
}
