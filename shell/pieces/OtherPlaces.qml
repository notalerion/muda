// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/widgets/clock/Widget.qml, which has its own places, and Planned.qml
// The clocks of other places for a panel, without a look: the first two of services.timelang. Moves on only while `live`
import QtQuick

QtObject {
    id: root

    property var services: null
    property date now
    property bool live: false

    readonly property var lang: root.services?.timelang ?? null
    readonly property var zones: (root.lang?.clocks ?? []).slice(0, 2)
    property date shown
    readonly property string asked: root.live ? `${root.shown.getHours()} ${root.zones.join()}` : ""

    readonly property Binding moving: Binding {
        target: root
        property: "shown"
        value: root.now
        when: root.live
        restoreMode: Binding.RestoreNone
    }

    function at(zone: string): var {
        const known = root.lang?.offsetOf(zone) !== undefined;
        const there = known ? root.lang.dateIn(zone, root.shown) : root.shown;
        return {
            name: root.lang?.clockName(zone) ?? "",
            time: known ? root.services.clock.time(there) : "",
            day: known ? root.lang.dayWord(there, root.shown) : ""
        };
    }

    onAskedChanged: {
        if (root.asked !== "")
            root.lang?.readOffsets();
    }
}
