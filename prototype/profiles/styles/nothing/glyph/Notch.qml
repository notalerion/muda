// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Notch.qml
// The wheel by its clicks: notch(1) away from oneself, notch(-1)
import QtQuick

MouseArea {
    signal notch(int d)
    property real acc: 0
    anchors.fill: parent
    acceptedButtons: Qt.NoButton
    scrollGestureEnabled: false
    onWheel: e => {
        const dy = (e.inverted ? -1 : 1) * (e.angleDelta.y || e.angleDelta.x);
        if (acc * dy < 0) acc = 0;
        acc += dy;
        while (Math.abs(acc) >= 120) {
            notch(Math.sign(acc));
            acc -= Math.sign(acc) * 120;
        }
    }
}
