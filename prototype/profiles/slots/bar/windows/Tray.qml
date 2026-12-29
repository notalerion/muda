// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tray/Tray.qml & TrayOverflowMenu.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    required property var services
    property bool barAtBottom: true
    property bool overflowOpen: false

    readonly property var pinnedItems: {
        const items = root.services.tray.items ?? [];
        const pins = root.services.tray.pinnedIds ?? [];
        const at = i => pins.indexOf(String(i?.id ?? ""));
        return items.filter(i => i && at(i) !== -1).sort((a, b) => at(a) - at(b));
    }
    readonly property var unpinnedItems: {
        const items = root.services.tray.items ?? [];
        const pins = root.services.tray.pinnedIds ?? [];
        return items.filter(i => i && pins.indexOf(String(i.id ?? "")) === -1);
    }

    // Dropped at x of the bar: among the icons there, or behind the arrow left of them
    function carry(id: string, x: real): void {
        const shown = root.pinnedItems.map(i => String(i.id)).filter(i => i !== id);
        const away = (root.services.tray.pinnedIds ?? []).filter(i => i !== id && !shown.includes(i));
        const start = overflowButton.visible ? overflowButton.width : 0;
        if (x >= start || start === 0)
            shown.splice(Math.max(0, Math.min(shown.length, Math.round((x - start) / 32 - 0.5))), 0, id);
        root.services.tray.setPins(shown.concat(away));
    }

    Layout.fillHeight: true
    spacing: 0

    BarIconButton {
        id: overflowButton

        visible: root.unpinnedItems.length > 0
        checked: root.overflowOpen
        barAtBottom: root.barAtBottom
        iconName: "chevron-down"
        iconMonochrome: true
        iconSize: 14
        iconGenuine: true
        iconRotation: (root.barAtBottom ? 180 : 0) + (root.overflowOpen ? 180 : 0)
        tooltipText: root.services.i18n.tr("Show hidden icons")

        Behavior on iconRotation {
            animation: Looks.transition.rotate.createObject(this)
        }

        onClicked: {
            overflowPopup.toggle();
        }

        BarPopup {
            id: overflowPopup

            anchorItem: overflowButton
            barAtBottom: root.barAtBottom
            onActiveChanged: root.overflowOpen = overflowPopup.active

            contentItem: GridLayout {
                anchors.centerIn: parent
                columns: Math.max(1, Math.min(4, Math.ceil(Math.sqrt(root.unpinnedItems.length))))
                columnSpacing: 2
                rowSpacing: 2

                Repeater {
                    model: overflowPopup.active ? root.unpinnedItems : []

                    TrayButton {
                        required property var modelData

                        item: modelData
                        services: root.services
                        barAtBottom: root.barAtBottom
                        isPinned: false
                        topInset: 0
                        bottomInset: 0
                        implicitWidth: 36
                        implicitHeight: 36
                        // Below the flyout is the bar
                        onCarried: (x, y) => {
                            const at = parent.mapToGlobal(x, y);
                            const own = root.mapToGlobal(0, 0);
                            const below = root.barAtBottom ? y > parent.height + 8 : y < -8;
                            if (below)
                                root.carry(itemId, at.x - own.x);
                        }
                    }
                }
            }
        }
    }

    Repeater {
        model: root.pinnedItems

        TrayButton {
            required property var modelData

            item: modelData
            services: root.services
            barAtBottom: root.barAtBottom
            isPinned: true
            // Up into the flyout, or along the bar
            onCarried: (x, y) => root.carry(itemId, y < -8 || y > root.height + 8 ? -1 : x)
        }
    }
}
