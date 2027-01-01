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
    // Inside another flyout: that one stays open
    property bool nested: false
    property real closedAt: 0
    property bool barAtBottom: Looks.tokens?.bottom !== false
    property bool closing: false

    signal closed()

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
        if (root.active)
            root.closing = true;
    }

    function finishClose(): void {
        if (OpenPopup.current === root)
            OpenPopup.current = null;
        root.closing = false;
        root.active = false;
        root.closed();
    }

    active: false
    visible: active
    // What takes the keys, also those that reach the bar (BarContent.qml)
    readonly property Item body: root.item?.body ?? null

    sourceComponent: BarFrame {
        id: popupWindow

        readonly property Item body: root.contentItem ?? compLoader.item
        // It gets the keys, and a click anywhere else closes it
        readonly property var grab: Looks.services?.menuGrab ?? null
        readonly property var held: [popupWindow, root.anchorItem?.QsWindow.window].filter(Boolean)

        Connections {
            target: root

            function onClosingChanged(): void {
                if (root.closing)
                    popupWindow.way.close();
                else
                    popupWindow.way.open();
            }
        }

        Connections {
            target: popupWindow.way

            function onClosed(): void {
                root.finishClose();
            }
        }

        Connections {
            target: popupWindow.grab

            function onCleared(): void {
                root.closedAt = Date.now();
                root.close();
            }
        }

        visible: true
        grabFocus: !popupWindow.grab
        anchorItem: root.anchorItem
        barAtBottom: root.barAtBottom
        // qmllint disable incompatible-type
        anchor.adjustment: PopupAdjustment.ResizeY | PopupAdjustment.SlideX
        // qmllint enable incompatible-type
        card.implicitWidth: (popupWindow.body?.implicitWidth ?? 0) + root.padding * 2
        card.implicitHeight: (popupWindow.body?.implicitHeight ?? 0) + root.padding * 2
        // The clear edge around it counts as outside
        area.acceptedButtons: Qt.AllButtons
        onPressedBeside: root.close()
        onVisibleChanged: {
            if (!popupWindow.visible && root.active) {
                root.closedAt = Date.now();
                Qt.callLater(root.finishClose);
            }
        }

        Component.onCompleted: {
            popupWindow.way.open();
            if (root.contentItem)
                root.contentItem.parent = inside;
            popupWindow.body?.forceActiveFocus();
            popupWindow.grab?.hold(popupWindow.held);
        }
        Component.onDestruction: {
            // The bar stays for the menu that took its place
            const next = OpenPopup.current && OpenPopup.current !== root;
            popupWindow.grab?.drop(root.nested || next ? [popupWindow] : popupWindow.held);
            if (root.contentItem && root.contentItem.parent === inside)
                root.contentItem.parent = root;
        }

        // Clicks between the rows stay inside
        MouseArea {
            id: inside

            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            focus: true
            Keys.onEscapePressed: root.close()

            Loader {
                id: compLoader

                active: root.contentItem === null && root.contentComponent !== null
                sourceComponent: root.contentComponent
            }
        }
    }
}
