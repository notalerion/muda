// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

// The settings of the terminal module, for the settings page of any style
QtObject {
    id: root

    property var modules: null // ModuleManager

    readonly property var entry: (root.modules?.modules ?? []).find(m => m.name === "terminal") ?? null
    readonly property bool enabled: root.entry?.enabled === true
    // [{ key, type, label, description, min, max, step, unit, default }]
    readonly property var settings: root.entry?.settings ?? []
    property var waiting: ({}) // chosen, not written yet

    function load(): void {
        root.modules?.refresh();
    }

    function value(key: string): var {
        return root.waiting[key] ?? root.entry?.profileOverrides?.[root.modules.worn().styles[0]]?.[key] ?? root.entry?.values?.[key] ?? root.settings.find(s => s.key === key)?.default;
    }

    function set(key: string, value: var): void {
        root.waiting = Object.assign({}, root.waiting, { [key]: value });
        root.modules?.setSetting("terminal", key, value, "");
    }

    // For modules/terminal/kitty/command_end.py
    readonly property string words: JSON.stringify({
        terminal: Tr.tr("Terminal"),
        done: Tr.tr("Finished after %1"),
        failed: Tr.tr("Failed after %1 (code %2)")
    })
    readonly property FileView wordsFile: FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-terminal-words.json`
        preload: false
        printErrors: false
    }

    function writeWords(): void {
        if (root.wordsFile?.path)
            root.wordsFile.setText(root.words);
    }

    onWordsChanged: root.writeWords()
    Component.onCompleted: root.writeWords()
    onEntryChanged: root.waiting = ({})
}
