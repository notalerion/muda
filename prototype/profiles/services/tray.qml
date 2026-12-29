import QtQuick

QtObject {
    id: root

    property var items: []
    property var pinnedIds: []

    function togglePin(id) {
        const key = String(id ?? "");
        setPins(pinnedIds.includes(key) ? pinnedIds.filter(p => p !== key) : [...pinnedIds, key]);
    }

    function setPins(ids) {
        pinnedIds = ids.map(String);
    }
}
