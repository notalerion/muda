// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/twins/notepad.qml, which makes only its letters larger
// The content of a window, larger or smaller with Ctrl and +, - or 0. Never so large that less than the smallest window fits
import QtQuick

Item {
    id: root

    property bool zooms: true
    property size least: Qt.size(320, 240)
    property real wanted: 1
    readonly property real most: Math.max(1, Math.min(3, (root.parent?.width ?? 0) / root.least.width, ((root.parent?.height ?? 0) - root.y) / (root.least.height - root.y)))
    readonly property real zoom: root.zooms ? Math.min(root.wanted, root.most) : 1

    function to(zoom: real): void {
        root.wanted = Math.max(0.5, Math.min(root.most, Math.round(zoom * 10) / 10));
    }

    width: (root.parent?.width ?? 0) / root.zoom
    height: ((root.parent?.height ?? 0) - root.y) / root.zoom
    scale: root.zoom
    transformOrigin: Item.TopLeft

    Shortcut {
        enabled: root.zooms
        sequences: ["Ctrl++", "Ctrl+="]
        onActivated: root.to(root.zoom + 0.1)
    }

    Shortcut {
        enabled: root.zooms
        sequences: ["Ctrl+-"]
        onActivated: root.to(root.zoom - 0.1)
    }

    Shortcut {
        enabled: root.zooms
        sequences: ["Ctrl+0"]
        onActivated: root.to(1)
    }
}
