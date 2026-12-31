// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/components/Anim.qml
import QtQuick

NumberAnimation {
    property int ms: 200
    property list<real> curve: Motion.quick

    duration: Motion.time(ms)
    easing.type: Easing.BezierSpline
    easing.bezierCurve: curve
}
