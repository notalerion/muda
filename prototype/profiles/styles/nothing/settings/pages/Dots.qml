// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// How full something is, as one row of dots
Row {
    id: root

    property var kit: null
    property real level: 0
    property bool bad: root.level > 0.9
    readonly property int count: Math.max(1, Math.floor(root.width / 10))
    readonly property int lit: root.level > 0 ? Math.max(1, Math.round(Math.min(1, root.level) * root.count)) : 0

    spacing: 4
    height: 6

    Repeater {
        model: root.count

        Rectangle {
            required property int index

            width: 6
            height: 6
            radius: 3
            // Red when nearly full
            color: (index >= root.lit ? root.kit?.trackBg : root.bad ? root.kit?.danger : root.kit?.trackFill) ?? "#262626"
        }
    }
}
