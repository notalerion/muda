// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property alias name: groupName.text

    Layout.fillWidth: true
    spacing: 8

    Head {
        id: groupName
    }
}
