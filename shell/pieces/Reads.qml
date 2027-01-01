// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/Page.qml of windows (holds), lookWhoHolds of IdleMonitors.qml and some thirty pairs of Component.onCompleted and onDestruction.
// Services that work only while somebody reads them: who shows them has one of these, and each is told once when the reading begins and once when it ends.
// of: one service or a list. A service may be gone before its reader when the shell ends.
// Not by the bindings themselves: a panel that is closed and kept still has them.
import QtQuick

QtObject {
    id: root

    property var of: null
    property string by: "hold"
    property bool when: true

    property bool there: false
    readonly property var wanted: root.there && root.when ? [].concat(root.of).filter(Boolean) : []
    property var held: []

    function end(services: var): void {
        for (const service of services)
            service[root.by]?.(false);
    }

    onWantedChanged: {
        const before = root.held;
        root.held = root.wanted;
        root.end(before.filter(service => !root.held.includes(service)));
        for (const service of root.held.filter(service => !before.includes(service)))
            service[root.by](true);
    }
    Component.onCompleted: root.there = true
    Component.onDestruction: root.end(root.held)
}
