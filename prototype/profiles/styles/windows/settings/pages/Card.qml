// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// A free card: whatever is put in it, 16 px from the edge
Rectangle {
    id: root

    property var page: null
    property int pad: 16
    readonly property real needed: inner.childrenRect.height + root.pad * 2
    default property alias content: inner.data

    width: root.page?.width ?? 0
    height: root.needed
    radius: root.page?.kit?.cardRadius ?? 4
    color: root.page?.kit?.cardColor ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    Item {
        id: inner

        x: root.pad
        y: root.pad
        width: root.width - root.pad * 2
        height: childrenRect.height
    }
}
