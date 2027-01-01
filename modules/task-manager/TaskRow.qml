// SPDX-License-Identifier: GPL-3.0-or-later
// From: Processes.qml of the three styles, which each had it
import QtQuick

Item {
    id: root

    required property int index
    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var item: monitor?.rows[index] ?? ({ type: "head", key: "", label: "" })
    readonly property bool title: item.type === "head"
    readonly property bool task: item.type === "task"
    readonly property bool numbers: task || item.type === "part"
    readonly property bool current: !title && monitor?.selected === item.key
    readonly property string label: task && item.count > 1 ? `${item.label} (${item.count})` : item.label

    function pick(): void {
        root.ui.takeKeys();
        root.monitor.selected = root.item.key;
    }

    function toggle(): void {
        if (root.item.canOpen)
            root.monitor.toggle(root.item.key);
    }
}
