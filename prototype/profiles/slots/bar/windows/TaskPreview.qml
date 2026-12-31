// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/TaskPreview.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../../../styles/windows"

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    required property bool tasksHovered
    required property var services
    property var allTaskEntries: []
    property string activeAppId: ""
    readonly property var appEntry: {
        if (root.activeAppId !== "") {
            const list = root.allTaskEntries ?? [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && String(list[i].appId ?? "") === root.activeAppId)
                    return list[i];
            }
        }
        return null;
    }
    readonly property var windows: root.appEntry?.toplevels ?? []
    property Item anchorItem: null
    property bool barAtBottom: Looks.tokens?.bottom !== false
    property real visualMargin: 12
    property real ambientShadowWidth: 1

    function close(): void {
        motion.reset();
        root.visible = false;
    }

    function open(): void {
        if (!root.visible) {
            root.visible = true;
            motion.open();
        }
    }

    function show(entry: var, button: Item): void {
        if (!entry || !entry.toplevels || entry.toplevels.length === 0) {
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
    color: "transparent"
    implicitWidth: previewCard.implicitWidth + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
    implicitHeight: previewCard.implicitHeight + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)

    anchor {
        // qmllint disable incompatible-type
        adjustment: PopupAdjustment.Slide
        item: root.anchorItem
        gravity: root.barAtBottom ? Edges.Top : Edges.Bottom
        edges: root.barAtBottom ? Edges.Top : Edges.Bottom
        // qmllint enable incompatible-type
    }

    Timer {
        interval: 250
        running: root.visible && !hoverChecker.containsMouse && !root.tasksHovered && !hold.containsDrag && !windowList.draggedTile
        onTriggered: root.close()
    }

    MouseArea {
        id: hoverChecker

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton

        DragHold {
            id: hold

            anchors.fill: parent
        }

        Item {
            id: previewBody

            anchors.fill: parent
            opacity: motion.fade
            transform: Translate {
                y: (1 - motion.progress) * (root.barAtBottom ? 16 : -16)
            }

            PanelMotion {
                id: motion
            }

            WAmbientShadow {
                target: previewCard
            }

            Rectangle {
                id: previewCard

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
                clip: true

                implicitHeight: windowList.implicitHeight + 8
                implicitWidth: Math.max(216, windowList.implicitWidth + 8)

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
        }
    }
}
