// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the Loaders of the widget boards in the three styles
// Where a calendar shows one day (services.calendar.page) over its month. Half-written words stay when the panel closes
import QtQuick

Loader {
    id: root

    property var services: null
    property bool live: true
    readonly property var calendar: root.services?.calendar ?? null
    readonly property bool can: Boolean(root.calendar?.there)
    readonly property bool shown: root.item !== null

    function show(day: string): void {
        if (root.can)
            root.setSource(root.calendar.page, { calendar: root.calendar, engine: root.services.widgets.engine, day });
    }

    function write(day: string, entry: var): void {
        root.show(day);
        root.item?.write(entry);
    }

    function close(): void {
        root.source = "";
    }

    function rest(): void {
        if (root.item && !root.item.writing)
            root.close();
    }

    Component.onCompleted: {
        const half = root.can ? root.calendar.half : null;
        if (!half)
            return;
        root.show(half.day);
        root.item?.goOn(half);
    }
    onLoaded: root.item.live = Qt.binding(() => root.live)
    onLiveChanged: {
        if (!root.live)
            root.rest();
    }

    Connections {
        target: root.item
        ignoreUnknownSignals: true

        function onClosed(): void {
            root.close();
        }
    }
}
