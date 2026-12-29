// SPDX-License-Identifier: GPL-3.0-or-later
// A list that scrolls when it does not fit
import QtQuick

ListView {
    id: root

    clip: true
    spacing: 4
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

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
