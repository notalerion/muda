// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/altTab, where each style had its own
// What is inside Alt+Tab, without a look: rows for the room there is, keys, the chosen row in view. The style gives the sizes.
import QtQuick

Item {
    id: root

    required property var services
    required property PanelWay motion
    required property Flickable list
    property string screenName: ""
    property bool panelVisible: true

    property int tileSpacing: 24
    property int headerHeight: 42
    property int previewHeight: 120
    property int minPreviewWidth: 164
    property int maxPreviewWidth: 300
    property int maxInnerWidth: 240
    property var otherKeys: ({}) // key pressed: key meant

    readonly property real openProgress: root.motion.progress
    readonly property var switcher: root.services.switcher
    readonly property var arrangedRows: root.panelVisible ? root.switcher.rows({
        spacing: root.tileSpacing,
        room: root.maxInnerWidth,
        header: root.headerHeight,
        preview: root.previewHeight,
        minWidth: root.minPreviewWidth,
        maxWidth: root.maxPreviewWidth
    }) : []
    readonly property size rowsSize: root.switcher.sizeOf(root.arrangedRows, root.tileSpacing)

    signal opening()
    signal closeRequested()
    signal closed()

    function showChosenRow(): void {
        const row = root.arrangedRows.findIndex(r => r.some(tile => tile.flatIndex === root.switcher.index));
        if (row < 0)
            return;
        const height = root.headerHeight + root.previewHeight;
        const top = row * (height + root.tileSpacing) - root.list.topMargin;
        const bottom = row * (height + root.tileSpacing) + height + root.list.bottomMargin - root.list.height;
        root.list.contentY = Math.min(top, Math.max(bottom, root.list.contentY));
    }

    function open(step: int, holdsAlt: bool): void {
        root.opening();
        root.list.contentY = 0;
        root.switcher.begin(root.screenName, step, holdsAlt);
        root.motion.open();
        root.forceActiveFocus();
    }

    function close(): void {
        root.switcher.altHeld = false;
        root.motion.close();
    }

    focus: true

    onPanelVisibleChanged: {
        if (root.panelVisible)
            return;
        root.switcher.end(root.screenName);
        root.motion.reset();
    }
    Component.onDestruction: root.services?.switcher?.end(root.screenName)

    Keys.onPressed: event => event.accepted = root.switcher.press(root.otherKeys[event.key] ?? event.key, event.modifiers, event.isAutoRepeat, root.arrangedRows)
    Keys.onReleased: event => event.accepted = root.switcher.release(event.key, event.isAutoRepeat)

    Connections {
        target: root.panelVisible ? root.switcher : null

        function onStepped(): void {
            root.showChosenRow();
        }
    }

    Connections {
        target: root.motion

        function onClosed(): void {
            root.closed();
        }
    }

    HoverHandler {
        id: pointer

        onPointChanged: root.switcher.pointerAt(pointer.point.position.x, pointer.point.position.y)
    }
}
