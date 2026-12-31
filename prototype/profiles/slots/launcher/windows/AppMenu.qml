// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WMenu {
    id: root

    required property string appId
    required property var services
    required property StartPins pins

    readonly property var signs: ({ open: "open", properties: "wrench", uninstall: "delete" })
    readonly property var entries: root.services.apps.menu(root.appId, ["favourite", "bar"]).map(e => e.id === "favourite" ? root.startPin : e)
    readonly property var startPin: {
        const on = root.pins.has(root.appId);
        return {
            id: "favourite",
            on: on,
            text: on ? root.services.i18n.tr("Unpin from Start") : root.services.i18n.tr("Pin to Start"),
            run: () => root.pins.toggle(root.appId)
        };
    }

    signal left

    function signOf(entry: var): string {
        return ["favourite", "bar"].includes(entry.id) ? (entry.on ? "pin-off" : "pin") : root.signs[entry.id] ?? "";
    }

    downDirection: true
    hasIcons: true

    Instantiator {
        model: root.entries
        onObjectAdded: (index, item) => root.insertItem(index, item)
        onObjectRemoved: (index, item) => root.removeItem(item)

        delegate: WMenuItem {
            required property var modelData

            icon.name: root.signOf(modelData)
            text: modelData.text
            onTriggered: {
                const entry = modelData;
                if (entry.leaves)
                    root.left();
                entry.run();
            }
        }
    }
}
