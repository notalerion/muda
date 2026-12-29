// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Item {
    id: root

    default property Item contentItem
    property Item shadow: WRectangularShadow {
        target: root.contentItem
    }

    implicitWidth: root.contentItem?.implicitWidth ?? 0
    implicitHeight: root.contentItem?.implicitHeight ?? 0
    children: root.contentItem ? [root.shadow, root.contentItem] : []
}
