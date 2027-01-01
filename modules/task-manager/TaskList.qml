// SPDX-License-Identifier: GPL-3.0-or-later
// From: Processes.qml of the three styles, which each had it
import QtQuick

ListView {
    id: root

    property var monitor: null

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    // Rows come and go at the end only and look up what they show. A list as model would build
    // every row again each second, and a click between press and release would be lost.
    model: ListModel {
        readonly property int wanted: root.monitor?.rows.length ?? 0

        function fit(): void {
            while (count < wanted)
                append({ slot: 0 });
            if (count > wanted)
                remove(wanted, count - wanted);
        }

        onWantedChanged: fit()
        Component.onCompleted: fit()
    }

    Hold {
        parent: root
        monitor: root.monitor
    }

    Connections {
        target: root.monitor

        function onSelectedChanged(): void {
            const at = root.monitor.rows.findIndex(r => r.key === root.monitor.selected);
            if (at >= 0)
                root.positionViewAtIndex(at, ListView.Contain);
        }
    }
}
