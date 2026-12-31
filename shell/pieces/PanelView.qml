// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at OverviewContent.qml and the panels of both styles, which each had their own way to open and close
// What a style draws in a PanelSurface: a picture and its way in and out.
import QtQuick

Item {
    id: root

    required property PanelWay motion
    // null: the picture takes the keyboard itself
    property Item firstFocus: root

    signal opening()
    signal closeRequested()

    focus: true
}
