// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A row with a slider, 0 to 1
SliderRow {
    id: root

    property string icon: ""
    property string title: ""
    property real level: 0

    signal moved(level: real)

    width: parent?.width ?? 0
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
