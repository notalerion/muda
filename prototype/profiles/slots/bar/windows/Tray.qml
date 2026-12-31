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

    // Ours, only while there is a drive to take out: "Safely Remove Hardware and Eject Media"
    readonly property var drives: root.services.devices?.drives ?? []
    readonly property var ejectItem: ({
            id: "muda-eject",
            title: root.services.i18n.tr("Safely Remove Hardware and Eject Media"),
            icon: "image://icon/drive-removable-media-usb",
            rows: [
                { text: root.services.i18n.tr("Open Devices and Printers"), action: () => root.services.session.openSettings("devices") },
                { type: "separator" },
                ...[].concat(...root.drives.map(d => [
                    { text: root.services.i18n.tr("Eject %1").arg(d.name), enabled: root.services.devices.ejecting === "", action: () => root.services.devices.eject(d.id) },
                    ...d.volumes.map(v => ({ text: `-   ${root.services.devices.title(v, d)}  ${root.services.devices.size(v)}`, enabled: false }))
                ]))
            ]
        })
    readonly property var items: [...(root.services.tray.items ?? []), ...(root.drives.length > 0 ? [root.ejectItem] : [])]

    readonly property var pinnedItems: {
        const items = root.items;
        const pins = root.services.tray.pinnedIds ?? [];
        const at = i => pins.indexOf(String(i?.id ?? ""));
        return items.filter(i => i && at(i) !== -1).sort((a, b) => at(a) - at(b));
    }
    readonly property var unpinnedItems: {
        const items = root.items;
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

    // Win + T / Win + B: the button chosen with the keyboard, -1 for none
    property int keyAt: -1

    function keyButtons(): var {
        return [...(overflowButton.visible ? [overflowButton] : []), ...root.pinnedItems.map((b, i) => trayButtons.itemAt(i)).filter(Boolean)];
    }

    function startKeys(): bool {
        root.keyAt = root.keyButtons().length > 0 ? 0 : -1;
        return root.keyAt >= 0;
    }

    function moveKey(by: int): void {
        const n = root.keyButtons().length;
        if (n > 0)
            root.keyAt = (root.keyAt + by + n) % n;
    }

    function endKeys(): void {
        root.keyAt = -1;
    }

    function press(at: int): void {
        root.keyButtons()[at]?.clicked();
    }

    Rectangle {
        readonly property Item over: root.keyAt < 0 ? null : root.keyButtons()[root.keyAt] ?? null

        parent: overKeys
        visible: over !== null
        x: (over?.x ?? 0) + 1
        y: 4
        width: (over?.width ?? 0) - 2
        height: root.height - 8
        z: 5
        color: "transparent"
        radius: Looks.radius.medium
        border.width: 2
        border.color: Looks.colors.fg
    }

    Item {
        id: overKeys

        Layout.preferredWidth: 0
        Layout.alignment: Qt.AlignTop
        z: 5
    }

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
        id: trayButtons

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
