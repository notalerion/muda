// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Rectangle {
    id: root

    property bool shiny: true
    property color borderColor: ColorUtils.transparentize(Looks.colors.bg1Hover, 0.7)
    property color internalBorderColor: ColorUtils.transparentize(root.borderColor, root.shiny ? 0.0 : 1.0)

    color: Looks.colors.bg1Hover
    radius: Looks.radius.medium

    Behavior on color {
        ColorAnimation {
            duration: 80
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }
    }

    Behavior on internalBorderColor {
        ColorAnimation {
            duration: 80
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }
    }

    onInternalBorderColorChanged: borderCanvas.requestPaint()
    onWidthChanged: borderCanvas.requestPaint()
    onRadiusChanged: borderCanvas.requestPaint()

    Canvas {
        id: borderCanvas

        anchors.fill: parent
        rotation: Looks.dark ? 0 : 180
        onPaint: {
            if (width <= 0 || height <= 0)
                return;
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const bc = root.internalBorderColor;
            const r = root.radius;
            const fadeLength = Math.max(1, r);
            const fadeLengthPercent = Math.min(0.5, fadeLength / width);

            const grad = ctx.createLinearGradient(0, 0, width, 0);
            grad.addColorStop(0, Qt.rgba(bc.r, bc.g, bc.b, 0));
            grad.addColorStop(fadeLengthPercent, bc);
            grad.addColorStop(1 - fadeLengthPercent, bc);
            grad.addColorStop(1, Qt.rgba(bc.r, bc.g, bc.b, 0));

            ctx.strokeStyle = grad;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(r, 0.5);
            ctx.lineTo(width - r, 0.5);
            ctx.arcTo(width, 0.5, width, r + 0.5, r);
            ctx.moveTo(width - r, 0.5);
            ctx.arcTo(0, 0.5, 0, r + 0.5, r);
            ctx.stroke();
        }
    }
}
