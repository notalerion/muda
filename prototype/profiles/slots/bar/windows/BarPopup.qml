// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarPopup.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

Loader {
    id: root

    property Item contentItem: null
    property Component contentComponent: null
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
        if ((root.active && !root.closing) || Date.now() - root.closedAt < 250)
            root.close();
        else
            root.open();
    }

    // The item is its own button or lies in it
    function holds(item: Item): bool {
        const body = (root.item as PopupWindow)?.body ?? root.contentItem;
        for (let i = item; i; i = i.parent) {
            if (i === body || i === root.anchorItem)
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
        root.closing = false;
        root.active = false;
        root.closed();
    }

    function updateAnchor(): void {
        root.anchorUpdateRequested();
    }

    active: false
    visible: active
    // What takes the keys, also those that reach the bar (BarContent.qml)
    readonly property Item body: root.item?.body ?? null

    // qmllint disable uncreatable-type
    sourceComponent: PopupWindow {
        // qmllint enable uncreatable-type
        id: popupWindow

        readonly property real slideOffset: (1 - motion.progress) * (root.barAtBottom ? 16 : -16)
        readonly property Item body: root.contentItem ?? compLoader.item

        Connections {
            target: root

            function onClosingChanged(): void {
                if (root.closing)
                    motion.close();
                else
                    motion.open();
            }

            function onAnchorUpdateRequested(): void {
                // qmllint disable unresolved-type
                popupWindow.anchor.updateAnchor();
                // qmllint enable unresolved-type
            }
        }

        visible: true
        // It gets the keys, and a click anywhere else closes it
        readonly property var grab: Looks.services?.menuGrab ?? null
        readonly property var held: [popupWindow, root.anchorItem?.QsWindow.window].filter(Boolean)
        grabFocus: !popupWindow.grab

        Connections {
            target: popupWindow.grab

            function onCleared(): void {
                root.closedAt = Date.now();
                root.close();
            }
        }
        onVisibleChanged: {
            if (!popupWindow.visible && root.active) {
                root.closedAt = Date.now();
                Qt.callLater(root.finishClose);
            }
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
            motion.open();
            if (root.contentItem)
                root.contentItem.parent = realContent;
            popupWindow.body?.forceActiveFocus();
            popupWindow.grab?.hold(popupWindow.held);
        }
        Component.onDestruction: {
            // The bar stays for the menu that took its place
            const next = OpenPopup.current && OpenPopup.current !== root;
            popupWindow.grab?.drop(root.nested || next ? [popupWindow] : popupWindow.held);
            if (root.contentItem && root.contentItem.parent === realContent)
                root.contentItem.parent = root;
        }

        PanelMotion {
            id: motion

            onClosed: root.finishClose()
        }

        // The clear edge around it counts as outside
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.close()

            Item {
                anchors.fill: parent
                opacity: motion.fade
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

                    implicitWidth: (popupWindow.body?.implicitWidth ?? 0) + (root.padding * 2)
                    implicitHeight: (popupWindow.body?.implicitHeight ?? 0) + (root.padding * 2)

                    // Clicks between the rows stay inside
                    MouseArea {
                        id: inside

                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }

                    Loader {
                        id: compLoader

                        active: root.contentItem === null && root.contentComponent !== null
                        sourceComponent: root.contentComponent
                    }
                }
            }
        }
    }
}
