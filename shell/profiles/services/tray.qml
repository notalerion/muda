pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray

QtObject {
    id: root

    property bool active: false
    property var pinnedIds: []

    signal pinsChanged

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
        pinnedIds = cur;
        root.pinsChanged();
    }

    function setPins(ids) {
        pinnedIds = ids.map(String);
        root.pinsChanged();
    }
}
