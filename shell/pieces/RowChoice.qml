// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/launcher/windows/SearchPageContent.qml, nothing/LauncherPanel.qml and nothing/FileHits.qml, which each had it
// The chosen one of a list that is made anew while one looks at it: chosen by hand it stays by its key, else it is the first
import QtQuick

QtObject {
    id: root

    property var rows: []
    property int at: 0
    property string key: ""
    readonly property var current: root.rows[Math.max(0, Math.min(root.at, root.rows.length - 1))] ?? null

    function choose(at: int): void {
        root.at = at;
        root.key = root.rows[at]?.key ?? "";
    }

    function best(): void {
        root.at = 0;
        root.key = "";
    }

    function step(by: int): void {
        root.choose(Math.max(0, Math.min(root.rows.length - 1, root.at + by)));
    }

    onRowsChanged: {
        if (root.key === "")
            return;
        const at = root.rows.findIndex(r => r.key === root.key);
        if (at < 0)
            root.best();
        else
            root.at = at;
    }
}
