pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.Scheme

MouseArea {
    id: root

    property bool disabled
    property bool showHoverBackground: true
    property bool manualPressOverride
    property bool manualHoverOverride
    readonly property alias rect: base

    // Tab comes here and Space or Enter press, in windows that want it (`tabs`). Off where the thing around it has the keyboard
    property bool tab: QsWindow.window?.["tabs"] ?? false
    property real ringMargin: 0

    property bool shapeMorph
    property real stateOpacity: containsMouse || manualHoverOverride ? 0.08 : 0

    property real pressX: width / 2
    property real pressY: height / 2
    property real circleRadius
    property real circleOpacity: 0

    property alias color: base.color
    property alias radius: base.radius
    property alias topLeftRadius: base.topLeftRadius
    property alias topRightRadius: base.topRightRadius
    property alias bottomLeftRadius: base.bottomLeftRadius
    property alias bottomRightRadius: base.bottomRightRadius

    readonly property real endRadius: {
        const d1 = distSq(0, 0);
        const d2 = distSq(width, 0);
        const d3 = distSq(0, height);
        const d4 = distSq(width, height);
        return (Math.sqrt(Math.max(d1, d2, d3, d4)) + (shapeMorph ? 24 : 0)) * 1.3;
    }
    property real endRadiusAtPress

    function distSq(x: real, y: real): real {
        return (pressX - x) ** 2 + (pressY - y) ** 2;
    }

    function clamp(r: real): real {
        return Math.max(0, Math.min(r, width / 2, height / 2));
    }

    function press(x: real, y: real): void {
        pressX = x;
        pressY = y;
        fadeAnim.complete();
        circleRadius = 0;
        circleOpacity = 0.1;
        rippleAnim.restart();
        endRadiusAtPress = endRadius;
    }

    anchors.fill: parent
    enabled: !disabled
    activeFocusOnTab: tab && height > 0 // A row that is folded away is none

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return;
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        press(width / 2, height / 2);
        clicked(null);
    }
    cursorShape: disabled ? undefined : Qt.PointingHandCursor
    hoverEnabled: true

    onPressed: e => {
        // The mouse leaves no ring behind
        const at = Window.activeFocusItem;
        if (tab && at && !(at instanceof TextInput))
            at.focus = false;
        press(e.x, e.y);
    }

    onPressedChanged: {
        if (!(pressed || manualPressOverride) && !rippleAnim.running && circleOpacity > 0)
            fadeAnim.start();
    }

    onManualPressOverrideChanged: {
        if (!(pressed || manualPressOverride) && circleRadius > endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    onCircleRadiusChanged: {
        if (!(pressed || manualPressOverride) && circleRadius > endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    Anim {
        id: rippleAnim

        alwaysRunToEnd: true
        target: root
        property: "circleRadius"
        to: root.endRadius
        easing: Tokens.anim.standard
        duration: Tokens.anim.durations.expressiveSlowEffects * 2
    }

    Anim {
        id: fadeAnim

        target: root
        property: "circleOpacity"
        to: 0
        type: Anim.SlowEffects
    }

    StyledRect {
        id: base

        anchors.fill: parent
        opacity: root.stateOpacity
        color: Colours.palette.onSurface
        // Pick up radius from parent if it has one (parent can be anything with radius props)
        // qmllint disable missing-property
        radius: root.parent?.radius ?? 0
        topLeftRadius: root.parent?.topLeftRadius ?? radius ?? 0
        topRightRadius: root.parent?.topRightRadius ?? radius ?? 0
        bottomLeftRadius: root.parent?.bottomLeftRadius ?? radius ?? 0
        bottomRightRadius: root.parent?.bottomRightRadius ?? radius ?? 0
        // qmllint enable missing-property
    }

    Loader {
        anchors.fill: parent
        anchors.margins: root.ringMargin
        active: root.activeFocus

        sourceComponent: FocusRing {
            around: base
            out: -root.ringMargin
            border.color: root.ringMargin < 0 ? Colours.palette.onSurface : base.color
        }
    }

    Loader {
        id: circleLoader

        anchors.fill: parent
        active: root.circleOpacity > 0 || rippleAnim.running || fadeAnim.running

        sourceComponent: Shape {
            id: circle

            anchors.fill: parent
            opacity: root.circleOpacity
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: base.color
                fillGradient: RadialGradient {
                    centerX: root.pressX
                    centerY: root.pressY
                    centerRadius: root.circleRadius
                    focalX: centerX
                    focalY: centerY

                    GradientStop {
                        position: 0
                        color: Qt.alpha(base.color, 1)
                    }
                    GradientStop {
                        position: CUtils.clamp(1 - 0.2 * root.endRadius / root.circleRadius, 0.01, 0.99)
                        color: Qt.alpha(base.color, 1)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(base.color, CUtils.clamp((root.circleRadius / root.endRadius - 0.9) / 0.1, 0, 1))
                    }
                }

                startX: root.clamp(base.topLeftRadius)
                startY: 0

                PathLine {
                    x: root.width - root.clamp(base.topRightRadius)
                    y: 0
                }
                PathArc {
                    relativeX: root.clamp(base.topRightRadius)
                    relativeY: root.clamp(base.topRightRadius)
                    radiusX: root.clamp(base.topRightRadius)
                    radiusY: root.clamp(base.topRightRadius)
                }
                PathLine {
                    x: root.width
                    y: root.height - root.clamp(base.bottomRightRadius)
                }
                PathArc {
                    relativeX: -root.clamp(base.bottomRightRadius)
                    relativeY: root.clamp(base.bottomRightRadius)
                    radiusX: root.clamp(base.bottomRightRadius)
                    radiusY: root.clamp(base.bottomRightRadius)
                }
                PathLine {
                    x: root.clamp(base.bottomLeftRadius)
                    y: root.height
                }
                PathArc {
                    relativeX: -root.clamp(base.bottomLeftRadius)
                    relativeY: -root.clamp(base.bottomLeftRadius)
                    radiusX: root.clamp(base.bottomLeftRadius)
                    radiusY: root.clamp(base.bottomLeftRadius)
                }
                PathLine {
                    x: 0
                    y: root.clamp(base.topLeftRadius)
                }
                PathArc {
                    x: root.clamp(base.topLeftRadius)
                    y: 0
                    radiusX: root.clamp(base.topLeftRadius)
                    radiusY: root.clamp(base.topLeftRadius)
                }
            }
        }
    }

    Behavior on stateOpacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
