// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Group.qml of the style nothing. Rows that belong together, under a heading or none
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.modules.nexus

ColumnLayout {
    id: root

    property string title
    property bool first
    default property alias rows: body.data

    Layout.fillWidth: true
    Layout.topMargin: root.title === "" && !root.first ? Tokens.spacing.largeIncreased : 0
    spacing: Tokens.spacing.extraSmall / 2
    z: body.rows.some(r => r.z > 0) ? 10 : 0

    SectionHeader {
        visible: root.title !== ""
        first: root.first
        text: root.title
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight

        GroupRows {
            id: body

            width: parent.width
        }
    }
}
