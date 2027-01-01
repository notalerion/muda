// SPDX-License-Identifier: GPL-3.0-or-later
// From: the pages of Settings, where each had it
import QtQuick
import QtQuick.Layouts
import Caelestia.Config

PageBase {
    id: root

    default property alias pageRows: column.data
    property alias pageSpacing: column.spacing

    ColumnLayout {
        id: column

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2
    }
}
