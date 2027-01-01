// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Group.qml of the style nothing, whose rows stand side by side where there is room
import QtQuick
import Caelestia.Config
import qs.modules.nexus

Flow {
    id: root

    property bool joined: false
    property var rows: []
    property Item firstRow: null
    property Item lastRow: null

    onPositioningComplete: {
        const seen = Array.from(root.visibleChildren).filter(c => "first" in c);
        root.rows = seen;
        root.firstRow = seen[0] ?? null;
        root.lastRow = seen[seen.length - 1] ?? null;
    }
    spacing: root.joined ? 0 : SettingsKit.numberValue("rowSpacing", Tokens.spacing.extraSmall / 2)
}
