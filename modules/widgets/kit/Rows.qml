// SPDX-License-Identifier: GPL-3.0-or-later
// A list that scrolls when it does not fit; a row that is not whole at an edge fades, it is never cut through its letters
import QtQuick

ListView {
    id: root

    clip: true
    spacing: 4
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    function fade(): void {
        for (const row of root.contentItem.children) {
            if (row === root.headerItem || row === root.footerItem || row === root.highlightItem || !(row.height > 0))
                continue;
            const top = row.y - root.contentY;
            const seen = Math.min(top + row.height, root.height) - Math.max(top, 0);
            row.opacity = root.interactive && row.height < root.height ? Math.max(0, Math.min(1, (seen / row.height - 0.7) / 0.28)) : 1;
        }
    }

    onContentYChanged: root.fade()
    onContentHeightChanged: Qt.callLater(root.fade)
    onHeightChanged: Qt.callLater(root.fade)
    onCountChanged: Qt.callLater(root.fade)

    Rectangle {
        parent: root
        anchors.right: parent.right
        visible: root.interactive
        y: root.visibleArea.yPosition * root.height
        width: 3
        height: Math.max(16, root.visibleArea.heightRatio * root.height)
        radius: 1.5
        color: Kit.look.fade(Kit.look.sub, root.moving ? 0.8 : 0.35)
    }
}
