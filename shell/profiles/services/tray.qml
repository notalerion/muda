pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import qs.utils

QtObject {
    id: root

    property bool active: false
    required property Kept pins
    readonly property var pinnedIds: root.pins.values.pinnedTray.map(String)

    readonly property var items: root.active ? SystemTray.items.values.map(i => ({
        id: String(i.id ?? ""),
        title: String(i.title ?? ""),
        tooltipTitle: String(i.tooltipTitle ?? ""),
        icon: String(i.icon ?? ""),
        hasMenu: Boolean(i.hasMenu),
        item: i
    })) : []

    function togglePin(id) {
        const key = String(id ?? "");
        if (!key)
            return;
        const cur = [...pinnedIds];
        const idx = cur.indexOf(key);
        if (idx >= 0)
            cur.splice(idx, 1);
        else
            cur.push(key);
        root.setPins(cur);
    }

    function setPins(ids) {
        root.pins.change({ pinnedTray: ids.map(String) });
    }
}
