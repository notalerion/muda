// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tray/TrayButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

BarIconButton {
    id: root

    required property var item
    required property var services
    property bool isPinned: true
    // services.tray.items are plain copies; the real tray item is one level down
    readonly property var trayItem: root.item?.item ?? null

    readonly property string itemId: String(root.item?.id ?? "")
    readonly property string itemTooltip: {
        const tip = String(root.item?.tooltipTitle ?? root.item?.tooltip ?? "");
        const title = String(root.item?.title ?? root.itemId);
        const desc = String(root.trayItem?.tooltipDescription ?? "");
        let text = tip !== "" ? tip : title;
        if (desc !== "")
            text += " · " + desc;
        return text;
    }

    iconName: "apps"
    // Themes have white state icons for a dark panel. The symbolic drawing takes the colour of the bar
    readonly property string symbolicIcon: {
        const name = /^image:\/\/icon\/([^?\/]+)$/.exec(String(root.item?.icon ?? ""));
        // The icon of an application keeps its colours
        return name && root.services.apps.desktopId(name[1]) === "" ? root.services.apps.iconNamed(name[1].replace(/-symbolic$/, "") + "-symbolic") : "";
    }

    iconSource: root.symbolicIcon || root.services.apps.iconForTray(root.item)
    iconMonochrome: root.symbolicIcon !== ""
    tooltipText: root.itemTooltip

    // Some icons only have a menu
    onClicked: {
        if (root.trayItem?.onlyMenu || root.item?.rows)
            root.altAction();
        else
            root.trayItem?.activate();
    }
    middleClickAction: () => root.trayItem?.secondaryActivate()
    altAction: () => {
        if (root.trayItem?.hasMenu || root.item?.rows)
            menu.toggle();
    }

    signal carried(x: real, y: real)

    draggable: !root.options?.get("locked")
    opacity: root.dragging ? 0.3 : 1
    onDragMoved: (x, y) => {
        const at = root.parent.mapToItem(null, x, y);
        ghost.at = Qt.point(at.x, at.y);
        ghost.active = true;
    }
    onDropped: (x, y) => {
        ghost.active = false;
        if (!isNaN(x))
            root.carried(x, y);
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.trayItem?.scroll(event.angleDelta.y || event.angleDelta.x, event.angleDelta.y === 0)
    }

    Loader {
        id: ghost

        property point at

        active: false
        sourceComponent: DragGhost {
            from: root
            at: ghost.at
            picture: root.iconSource
        }
    }

    BarMenu {
        id: menu

        anchorItem: root
        barAtBottom: root.barAtBottom
        nested: !root.isPinned
        model: root.item?.rows ?? []
        handle: menu.active ? root.trayItem?.menu ?? null : null
    }
}
