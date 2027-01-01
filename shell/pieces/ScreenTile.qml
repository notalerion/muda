// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/ScreenMap.qml of windows and nothing, where each had its own
// One screen in ScreenPlaces, to drag; the style gives colours and corners and draws number and mark in it.
import QtQuick

Rectangle {
    id: root

    required property var places
    required property int index
    readonly property var page: root.places.page
    readonly property bool several: root.page?.screens.length > 1
    readonly property var screen: root.page?.screens[root.index] ?? null
    readonly property var spot: root.places.drawn?.find(s => s.name === root.screen?.name) ?? null
    readonly property bool selected: root.screen !== null && root.screen.name === root.page?.screen?.name
    readonly property bool main: root.several && root.screen?.name === root.page?.main
    readonly property real homeX: root.places.offX + ((root.spot?.x ?? 0) - root.places.minX) * root.places.zoom + 2
    readonly property real homeY: root.places.offY + ((root.spot?.y ?? 0) - root.places.minY) * root.places.zoom + 2

    x: root.homeX
    y: root.homeY
    z: area.drag.active ? 1 : 0
    width: (root.spot?.w ?? 0) * root.places.zoom - 4
    height: (root.spot?.h ?? 0) * root.places.zoom - 4
    border.width: 1

    MouseArea {
        id: area

        anchors.fill: parent
        cursorShape: root.several ? Qt.SizeAllCursor : Qt.ArrowCursor
        drag.target: root.several ? root : null
        drag.threshold: 4
        onPressed: root.page.chosen = root.screen.name
        onReleased: {
            if (!drag.active)
                return;
            const name = root.screen.name;
            const by = { x: (root.x - root.homeX) / root.places.zoom, y: (root.y - root.homeY) / root.places.zoom };
            const shift = RealSize.droppedBy(root.places.list, root.places.drawn, s => s.name === name, by);
            const from = root.places.list.find(s => s.name === name);
            // The drag took the place of the bindings
            root.x = Qt.binding(() => root.homeX);
            root.y = Qt.binding(() => root.homeY);
            if (shift && (shift.x !== 0 || shift.y !== 0))
                root.page.drop(name, from.x + shift.x, from.y + shift.y);
        }
    }
}
