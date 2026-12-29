// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarToolTip.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

WPopupToolTip {
    id: root

    property bool barAtBottom: Looks.tokens?.bottom !== false

    visualMargin: 2
    anchorEdges: root.barAtBottom ? Edges.Top : Edges.Bottom
    anchorGravity: root.barAtBottom ? Edges.Top : Edges.Bottom
}
