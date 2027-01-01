import QtQuick
import QtQuick.Templates
import Caelestia.Config
import Caelestia.Scheme
import qs.components

ScrollBar {
    id: root

    required property Flickable flickable
    property bool shouldBeActive
    property real nonAnimPosition
    property bool animating
    property bool _updatingFromFlickable: false
    property bool _updatingFromUser: false

    function shownPosition(): real {
        const room = flickable.contentHeight - flickable.height;
        return room > 0 ? Math.max(0, Math.min(1, flickable.contentY / room)) : 0;
    }

    function moveTo(newPos: real): void {
        _updatingFromUser = true;
        nonAnimPosition = newPos;
        const room = (flickable?.contentHeight ?? 0) - (flickable?.height ?? 0);
        const maxPos = 1 - size;
        if (room > 0)
            flickable.contentY = maxPos > 0 ? Math.max(0, Math.min(room, newPos / maxPos * room)) : 0;
    }

    onHoveredChanged: {
        if (hovered)
            shouldBeActive = true;
        else
            shouldBeActive = flickable.moving;
    }

    // Sync nonAnimPosition with Qt's automatic position binding
    onPositionChanged: {
        if (_updatingFromUser) {
            _updatingFromUser = false;
            return;
        }
        if (position === nonAnimPosition) {
            animating = false;
            return;
        }
        if (!animating && !_updatingFromFlickable && !fullMouse.pressed) {
            nonAnimPosition = position;
        }
    }

    Component.onCompleted: {
        if (flickable)
            nonAnimPosition = shownPosition();
    }
    implicitWidth: Tokens.padding.extraSmall

    contentItem: StyledRect {
        anchors.left: parent.left
        anchors.right: parent.right
        opacity: {
            if (root.size === 1)
                return 0;
            if (fullMouse.pressed)
                return 1;
            if (mouse.containsMouse)
                return 0.8;
            if (root.policy === ScrollBar.AlwaysOn || root.shouldBeActive)
                return 0.6;
            return 0;
        }
        radius: Tokens.rounding.full
        color: Colours.palette.secondary

        MouseArea {
            id: mouse

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // Sync nonAnimPosition with flickable when not animating
    Connections {
        function onContentYChanged() {
            if (!root.animating && !fullMouse.pressed) {
                root._updatingFromFlickable = true;
                root.nonAnimPosition = root.shownPosition();
                root._updatingFromFlickable = false;
            }
        }

        target: root.flickable
    }

    Connections {
        function onMovingChanged(): void {
            if (root.flickable.moving)
                root.shouldBeActive = true;
            else
                hideDelay.restart();
        }

        target: root.flickable
    }

    Timer {
        id: hideDelay

        interval: 600
        onTriggered: root.shouldBeActive = root.flickable.moving || root.hovered
    }

    CustomMouseArea {
        id: fullMouse

        function onWheel(event: WheelEvent): void {
            root.animating = true;
            let newPos = root.nonAnimPosition;
            if (event.angleDelta.y > 0)
                newPos = Math.max(0, root.nonAnimPosition - 0.1);
            else if (event.angleDelta.y < 0)
                newPos = Math.min(1 - root.size, root.nonAnimPosition + 0.1);
            root.moveTo(newPos);
        }

        anchors.fill: parent
        preventStealing: true

        onPressed: event => {
            root.animating = true;
            root.moveTo(Math.max(0, Math.min(1 - root.size, event.y / root.height - root.size / 2)));
        }

        onPositionChanged: event => {
            root.moveTo(Math.max(0, Math.min(1 - root.size, event.y / root.height - root.size / 2)));
        }
    }

    Behavior on position {
        enabled: !fullMouse.pressed

        Anim {}
    }
}
