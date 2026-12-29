// SPDX-License-Identifier: GPL-3.0-or-later
// Line between menu items, from edge to edge as in Windows 11
import QtQuick
import QtQuick.Controls

MenuSeparator {
    id: root

    width: ListView.view?.width ?? implicitWidth
    topPadding: 1
    bottomPadding: 1
    leftPadding: 0
    rightPadding: 0
    background: null
    contentItem: Rectangle {
        implicitWidth: 96
        implicitHeight: 1
        color: Looks.dark ? "#15FFFFFF" : "#0F000000"
    }
}
