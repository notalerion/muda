// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A slider inside an Expander, from `from` to `to` in whole numbers
InnerRow {
    id: root

    property int from: 0
    property int to: 100
    property int value: 0
    property string unit: ""
    property real mark: 1

    signal picked(value: int)

    SliderRow {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 350
        height: 56
        kit: root.page.kit
        control: QtObject {
            readonly property bool enabled: root.enabled
            readonly property string icon: ""
            readonly property string label: ""
            readonly property real value: (root.value - root.from) / (root.to - root.from)
            readonly property real mark: root.mark
            readonly property string valueLabel: root.value + root.unit

            function moved(v: real): void {
                const next = Math.round(root.from + v * (root.to - root.from));
                if (next !== root.value)
                    root.picked(next);
            }
        }
    }
}
