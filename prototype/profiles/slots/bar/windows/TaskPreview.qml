// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/TaskPreview.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces

BarFrame {
    id: root

    required property bool tasksHovered
    required property var services
    property var allTaskEntries: []
    property string activeAppId: ""
    readonly property var appEntry: root.allTaskEntries.find(e => e.appId === root.activeAppId) ?? null
    readonly property var windows: root.appEntry?.windows ?? []

    function close(): void {
        root.way.reset();
        root.visible = false;
    }

    function open(): void {
        if (!root.visible) {
            root.visible = true;
            root.way.open();
        }
    }

    function show(entry: var, button: Item): void {
        if (!entry?.windows.length) {
            root.close();
            return;
        }
        root.activeAppId = String(entry.appId ?? "");
        root.anchorItem = button;
        // qmllint disable unresolved-type
        root.anchor.updateAnchor();
        // qmllint enable unresolved-type
        root.open();
    }

    // The last window closed, or its app went away
    onWindowsChanged: {
        if (root.visible && root.windows.length === 0)
            root.close();
    }

    visible: false
    // qmllint disable incompatible-type
    anchor.adjustment: PopupAdjustment.Slide
    // qmllint enable incompatible-type
    area.hoverEnabled: true
    card.clip: true
    card.implicitHeight: windowList.implicitHeight + 8
    card.implicitWidth: Math.max(216, windowList.implicitWidth + 8)

    Timer {
        interval: 250
        running: root.visible && !root.area.containsMouse && !root.tasksHovered && !hold.containsDrag && !windowList.draggedTile
        onTriggered: root.close()
    }

    under: DragHold {
        id: hold

        anchors.fill: parent
    }

    TaskPreviewList {
        id: windowList

        anchors.fill: parent
        anchors.margins: 4
        services: root.services
        windows: root.visible ? root.windows : []
        showing: root.visible
        maxWidth: (root.screen?.width ?? 1920) - 48
        maxHeight: (root.screen?.height ?? 1080) * 0.7
        onWindowActivated: root.close()
    }
}
