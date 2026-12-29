// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A card with a slider, 0 to 1
SliderRow {
    id: root

    property var page: null
    property string icon: ""
    property string title: ""
    property real level: 0

    signal moved(level: real)

    width: root.page?.width ?? 0
    drawCard: true
    kit: root.page?.kit ?? null
    control: QtObject {
        readonly property bool enabled: root.enabled
        readonly property string icon: root.icon
        readonly property string label: root.title
        readonly property real value: root.level
        readonly property string valueLabel: Math.round(root.level * 100) + "%"

        function moved(v: real): void {
            root.moved(v);
        }
    }
}
