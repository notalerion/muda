// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarPopup.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

Loader {
    id: root

    required property Item contentItem
    property Item anchorItem: parent
    property real padding: Looks.radius.large - Looks.radius.medium
    property bool noSmoothClosing: Looks.tokens?.smootherMenuAnimations === false
    // Inside another flyout: that one stays open
    property bool nested: false
    property real closedAt: 0
    property bool barAtBottom: Looks.tokens?.bottom !== false
    property real visualMargin: 12
    property real ambientShadowWidth: 1
    property bool closing: false

    signal closed()
    signal anchorUpdateRequested()

    // The press on its own button has already closed it: then a click must not open it again
    function toggle(): void {
        if (root.active || Date.now() - root.closedAt < 250)
            root.close();
        else
            root.open();
    }

    // The item is its own button or lies in it
    function holds(item: Item): bool {
        for (let i = item; i; i = i.parent) {
            if (i === root.contentItem || i === root.anchorItem)
                return true;
        }
        return false;
    }

    function open(): void {
        root.closing = false;
        if (!root.nested) {
            if (OpenPopup.current && OpenPopup.current !== root)
                OpenPopup.current.close();
            OpenPopup.current = root;
        }
        root.active = true;
    }

    function close(): void {
        if (!root.active)
            return;
        if (!root.noSmoothClosing)
            root.closing = true;
        else
            root.finishClose();
    }

    function finishClose(): void {
        if (OpenPopup.current === root)
            OpenPopup.current = null;
        root.closedAt = Date.now();
        root.closing = false;
        root.active = false;
        root.closed();
    }

    function updateAnchor(): void {
        root.anchorUpdateRequested();
    }

    active: false
    visible: active

    // qmllint disable uncreatable-type
    sourceComponent: PopupWindow {
        // qmllint enable uncreatable-type
        id: popupWindow

        property real slideOffset: root.barAtBottom ? 16 : -16
        property real contentOpacity: 0

        Connections {
            target: root

            function onClosingChanged(): void {
                if (root.closing)
                    closeAnim.start();
            }

            function onAnchorUpdateRequested(): void {
                // qmllint disable unresolved-type
                popupWindow.anchor.updateAnchor();
                // qmllint enable unresolved-type
            }
        }

        visible: true
        // The compositor closes it on a click anywhere else
        grabFocus: true
        onVisibleChanged: {
            if (!popupWindow.visible && root.active)
                Qt.callLater(root.finishClose);
        }
        color: "transparent"
        implicitWidth: realContent.implicitWidth + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
        implicitHeight: realContent.implicitHeight + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)

        anchor {
            // qmllint disable incompatible-type
            adjustment: PopupAdjustment.ResizeY | PopupAdjustment.SlideX
            item: root.anchorItem
            gravity: root.barAtBottom ? Edges.Top : Edges.Bottom
            edges: root.barAtBottom ? Edges.Top : Edges.Bottom
            // qmllint enable incompatible-type
        }

        Component.onCompleted: {
            openAnim.start();
            root.contentItem.parent = realContent;
            root.contentItem.forceActiveFocus();
        }

        ParallelAnimation {
            id: openAnim

            NumberAnimation {
                target: popupWindow
                property: "slideOffset"
                to: 0
                duration: 250
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0, 0, 0, 1, 1, 1]
            }
            NumberAnimation {
                target: popupWindow
                property: "contentOpacity"
                to: 1
                duration: 120
            }
        }

        SequentialAnimation {
            id: closeAnim

            ParallelAnimation {
                NumberAnimation {
                    target: popupWindow
                    property: "slideOffset"
                    to: root.barAtBottom ? 12 : -12
                    duration: 167
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [1, 0, 1, 1, 1, 1]
                }
                NumberAnimation {
                    target: popupWindow
                    property: "contentOpacity"
                    to: 0
                    duration: 120
                }
            }
            ScriptAction {
                script: root.finishClose()
            }
        }

        // The clear edge around it counts as outside
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.close()

            Item {
                anchors.fill: parent
                opacity: popupWindow.contentOpacity
                transform: Translate {
                    y: popupWindow.slideOffset
                }

                WAmbientShadow {
                    target: realContent
                }

                Rectangle {
                    id: realContent

                    z: 1
                    focus: true
                    Keys.onEscapePressed: root.close()

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: root.barAtBottom ? undefined : parent.top
                        bottom: root.barAtBottom ? parent.bottom : undefined
                        margins: root.ambientShadowWidth + root.visualMargin
                    }

                    color: Looks.colors.bg1Base
                    radius: Looks.radius.large
                    border {
                        width: 1
                        color: Looks.colors.bg0Border
                    }

                    implicitWidth: root.contentItem.implicitWidth + (root.padding * 2)
                    implicitHeight: root.contentItem.implicitHeight + (root.padding * 2)

                    // Clicks between the rows stay inside
                    MouseArea {
                        id: inside

                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }
                }
            }
        }
    }
}
