// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/components/Anim.qml
import QtQuick

NumberAnimation {
    duration: Motion.fading(120)
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Motion.quick
}
