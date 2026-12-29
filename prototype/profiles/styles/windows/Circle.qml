// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Rectangle {
    id: root

    property double diameter: 0

    implicitWidth: root.diameter
    implicitHeight: root.diameter
    radius: root.diameter / 2
}
