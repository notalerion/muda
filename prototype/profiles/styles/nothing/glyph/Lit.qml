// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/glyph/Lit.qml
// A bar at the edge of the screen whose lit pieces glow
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property int n
    property real f
    property bool vertical

    Seg {
        anchors.fill: parent
        n: root.n
        vertical: root.vertical
        f: 0
    }
    Seg {
        anchors.fill: parent
        n: root.n
        vertical: root.vertical
        f: root.f
        off: "transparent"
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.glow
            shadowBlur: 0.7
            blurMax: 20
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }
    }
}
