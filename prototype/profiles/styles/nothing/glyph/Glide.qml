// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/components/Anim.qml
import QtQuick

NumberAnimation {
    duration: Theme.t
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Theme.glide
}
