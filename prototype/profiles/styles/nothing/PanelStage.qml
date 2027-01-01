// SPDX-License-Identifier: GPL-3.0-or-later
// From: the same four panels as ViewPanel.qml
// Where the panel stands, as large as the screen wants it; what has the keyboard is scrolled into sight
import QtQuick
import "glyph"

FocusScope {
    id: root

    required property ViewPanel view
    property Flickable scrolls: null
    readonly property real s: Math.max(1, Theme.largerOn(root.view.screen))
    readonly property Item seen: root.scrolls ? root.Window.activeFocusItem : null

    function isInBody(item: Item): bool {
        for (let up = item?.parent ?? null; up; up = up.parent) {
            if (up === root.scrolls.contentItem)
                return true;
        }
        return false;
    }

    width: parent.width / root.s
    height: parent.height / root.s
    scale: root.s
    transformOrigin: Item.TopLeft
    focus: true
    enabled: root.view.open
    onSeenChanged: {
        if (!root.seen || !root.isInBody(root.seen))
            return;
        const body = root.scrolls;
        const y = root.seen.mapToItem(body.contentItem, 0, 0).y;
        if (y < body.contentY + 6)
            body.contentY = Math.max(0, y - 6);
        else if (y + root.seen.height + 6 > body.contentY + body.height)
            body.contentY = Math.max(0, Math.min(body.contentHeight, y + root.seen.height + 6) - body.height);
    }
}
