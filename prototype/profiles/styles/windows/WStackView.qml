// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

StackView {
    id: root

    property real moveDistance: 30
    property int pushDuration: 200
    property int fadeDuration: 80

    function home(): void {
        root.pop(null, StackView.Immediate);
        root.currentItem.opacity = 1;
        root.currentItem.x = 0;
    }

    clip: true
    background: null

    pushEnter: Way {
        fromX: -root.moveDistance
        fromOpacity: 0
    }
    pushExit: Way {
        toX: root.moveDistance
        toOpacity: 0
    }
    popEnter: Way {
        fromX: root.moveDistance
        fromOpacity: 0
    }
    popExit: Way {
        toX: -root.moveDistance
        toOpacity: 0
    }

    component Way: Transition {
        id: way

        property real fromX: 0
        property real toX: 0
        property real fromOpacity: 1
        property real toOpacity: 1

        XAnimator {
            from: way.fromX
            to: way.toX
            duration: Motion.time(root.pushDuration)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.quick
        }
        Move {
            property: "opacity"
            from: way.fromOpacity
            to: way.toOpacity
            duration: Motion.fading(root.fadeDuration)
            curve: Motion.even
        }
    }
}
