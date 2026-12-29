// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ListView {
    id: root

    spacing: 5
    property real removeOvershoot: 20
    property int dragIndex: -1
    property real dragDistance: 0
    property bool popin: true
    property bool animateAppearance: true
    property bool animateMovement: false
    property real scrollTargetY: 0
    property real touchpadScrollFactor: 100
    property real mouseScrollFactor: 50
    property real mouseScrollDeltaThreshold: 120
    property bool fasterTouchpadScroll: false

    function resetDrag() {
        root.dragIndex = -1;
        root.dragDistance = 0;
    }

    maximumFlickVelocity: 3500
    boundsBehavior: Flickable.DragOverBounds
    ScrollBar.vertical: StyledScrollBar {}

    MouseArea {
        visible: root.fasterTouchpadScroll
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheelEvent => {
            const delta = wheelEvent.angleDelta.y / root.mouseScrollDeltaThreshold;
            const factor = Math.abs(wheelEvent.angleDelta.y) >= root.mouseScrollDeltaThreshold ? root.mouseScrollFactor : root.touchpadScrollFactor;
            const maxY = Math.max(0, root.contentHeight - root.height);
            const base = scrollAnim.running ? root.scrollTargetY : root.contentY;
            const targetY = Math.max(0, Math.min(base - delta * factor, maxY));
            root.scrollTargetY = targetY;
            root.contentY = targetY;
            wheelEvent.accepted = true;
        }
    }

    Behavior on contentY {
        NumberAnimation {
            id: scrollAnim

            alwaysRunToEnd: true
            duration: 250
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.scroll
        }
    }

    onContentYChanged: {
        if (!scrollAnim.running)
            root.scrollTargetY = root.contentY;
    }

    displaced: Transition {
        enabled: root.animateMovement
        NumberAnimation {
            property: "y"
            duration: 170
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeInOut
        }
    }
}
