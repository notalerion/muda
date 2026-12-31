// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/components/CAnim.qml
import QtQuick

ColorAnimation {
    duration: Motion.fading(80)
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Motion.quick
}
