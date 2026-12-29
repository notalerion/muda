// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The settings of the terminal module, for the settings page of any style
QtObject {
    id: root

    property var modules: null // ModuleManager
    property string style: ""
    property string mode: "dark"
    property var tokens: ({})

    readonly property var entry: (root.modules?.modules ?? []).find(m => m.name === "terminal") ?? null
    readonly property bool enabled: root.entry?.enabled === true
    // [{ key, type, label, description, min, max, step, unit, default }]
    readonly property var settings: root.entry?.settings ?? []
    property var waiting: ({}) // chosen, not written yet

    function load(): void {
        root.modules?.refresh(root.style, root.mode);
    }

    function value(key: string): var {
        return root.waiting[key] ?? root.entry?.profileOverrides?.[root.style]?.[key] ?? root.entry?.values?.[key] ?? root.settings.find(s => s.key === key)?.default;
    }

    function set(key: string, value: var): void {
        root.waiting = Object.assign({}, root.waiting, { [key]: value });
        root.modules?.setSetting("terminal", key, value, "", root.style, root.mode, root.tokens);
    }

    onEntryChanged: root.waiting = ({})
}
