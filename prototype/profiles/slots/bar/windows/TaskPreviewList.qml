// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell

// The windows of one app: thumbnails side by side, or titles below each other when they do not fit
Flickable {
    id: root

    required property var services
    property var windows: []
    // Hidden previews must not capture anything
    property bool showing: true
    property real maxWidth: 1920
    property real maxHeight: 800

    readonly property int spacing: 4
    readonly property int tileWidth: 218 // the widest thumbnail with its margins
    readonly property bool compact: root.windows.length * (root.tileWidth + root.spacing) - root.spacing > root.maxWidth

    property var windowItems: []
    property var windowPool: ({})

    component PreviewWindow: QtObject {
        property string address: ""
        property string title: ""
        property string appId: ""
        property bool isMinimized: false
        property var wayland: null
    }

    Component {
        id: previewWinComp

        PreviewWindow {}
    }

    function syncWindows(): void {
        const src = root.windows ?? [];
        const live = ({});
        const next = new Array(src.length);
        for (let i = 0; i < src.length; i++) {
            const w = src[i];
            const addr = String(w?.address ?? "");
            live[addr] = true;
            let item = root.windowPool[addr] as PreviewWindow;
            if (!item) {
                item = previewWinComp.createObject(root) as PreviewWindow;
                root.windowPool[addr] = item;
            }
            if (item.address !== addr)
                item.address = addr;
            const nextTitle = String(w?.title ?? "");
            if (item.title !== nextTitle)
                item.title = nextTitle;
            const nextAppId = String(w?.appId ?? "");
            if (item.appId !== nextAppId)
                item.appId = nextAppId;
            const nextMin = Boolean(w?.isMinimized);
            if (item.isMinimized !== nextMin)
                item.isMinimized = nextMin;
            const nextWl = w?.wayland ?? null;
            if (item.wayland !== nextWl)
                item.wayland = nextWl;
            next[i] = item;
        }
        const keys = Object.keys(root.windowPool);
        for (let i = 0; i < keys.length; i++) {
            if (!live[keys[i]]) {
                const dead = root.windowPool[keys[i]];
                delete root.windowPool[keys[i]];
                dead?.destroy();
            }
        }
        if (root.windowItems.length !== next.length || root.windowItems.some((e, i) => e !== next[i]))
            root.windowItems = next;
    }

    onWindowsChanged: root.syncWindows()
    Component.onCompleted: root.syncWindows()

    signal windowActivated()
    property Item draggedTile: null

    implicitWidth: Math.min(root.maxWidth, root.compact ? 300 : grid.implicitWidth)
    implicitHeight: Math.min(root.maxHeight, grid.implicitHeight)
    contentWidth: root.width
    contentHeight: grid.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: root.contentHeight > root.height
    clip: root.interactive

    GridLayout {
        id: grid

        width: root.width
        columns: root.compact ? 1 : Math.max(1, root.windows.length)
        rowSpacing: 0
        columnSpacing: root.spacing

        Repeater {
            model: ScriptModel {
                objectProp: "address"
                values: root.windowItems
            }

            WindowPreview {
                id: tile

                required property var modelData

                Layout.fillWidth: true
                toplevel: tile.modelData
                services: root.services
                compact: root.compact
                showing: root.showing
                onWindowActivated: root.windowActivated()
                onDraggedChanged: {
                    if (tile.dragged)
                        root.draggedTile = tile;
                    else if (root.draggedTile === tile)
                        root.draggedTile = null;
                }
            }
        }
    }
}
