// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at GraphRow.qml of the style nothing
import QtQuick
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    implicitWidth: 360
    implicitHeight: graph.height + 28

    Graph {
        id: graph

        x: 16
        y: 12
        width: root.width - 32
        page: root
        title: String(root.control?.label ?? "")
        source: root.control?.source ?? null
        which: root.control?.which ?? 0
    }
}
