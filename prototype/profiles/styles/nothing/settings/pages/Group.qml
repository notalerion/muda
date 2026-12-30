// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Page (GPL-3.0)
import QtQuick
import ".."

Column {
    id: root

    property var kit: null
    property string title: ""
    default property alias rows: body.data

    width: parent?.width ?? 0
    z: body.children.some(c => c.expanded === true) ? 10 : 0
    spacing: 0

    SectionHeader {
        width: parent.width
        kit: root.kit
        text: root.title
    }
    Flow {
        id: body

        width: parent.width
    }
}
