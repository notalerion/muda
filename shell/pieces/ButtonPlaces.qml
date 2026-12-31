// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Toplevel.setRectangle of Quickshell; Hyprland 0.57.2 throws that away
// Tells the compositor where the button of each window stands, so that a minimized one goes there and comes from there
import QtQuick

Timer {
    id: root

    required property var wm
    required property string screenName
    property point origin: Qt.point(0, 0)
    required property var buttons
    property var movedBy: null

    onMovedByChanged: root.restart()
    onOriginChanged: root.restart()

    running: true
    interval: 300
    onTriggered: {
        const places = [];
        for (const { item, windows } of root.buttons()) {
            if (!item)
                continue;
            const box = item.mapToItem(null, 0, 0, item.width, item.height);
            for (const w of windows)
                places.push({ address: w.address, box: [box.x + root.origin.x, box.y + root.origin.y, box.width, box.height].map(Math.round) });
        }
        root.wm?.placeWindows?.(root.screenName, places);
    }
}
