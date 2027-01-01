// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.I18n
import qs.components
import qs.modules.look
import qs.modules.nexus
import qs.services

// Backup power on the screen: the change once, the small panel behind the mark of the bar, and the last minute.
// The mark itself belongs to the bar of each style. Nothing is loaded while the battery has enough.
// Caelestia has its own places for the first two: a toast, and the popout of its bar (bar/popouts/Battery.qml).
Scope {
    id: root

    readonly property string mainScreen: SettingsKit.services?.displays?.main ?? Quickshell.screens[0]?.name ?? ""
    property bool telling: false

    Connections {
        target: Reserve

        function onBegun(): void {
            if (Look.own) {
                measured.start();
                return;
            }
            root.telling = true;
            gone.restart();
        }
        function onOnChanged(): void {
            if (!Reserve.on)
                root.telling = false;
        }
    }

    // A toast does not change any more: the first look at the battery comes before it
    Timer {
        id: measured

        interval: 1000
        onTriggered: {
            if (Reserve.on && !Reserve.ending)
                Toaster.toast(Tr.tr("Backup power"), Reserve.timeText === "" ? Tr.tr("Save your work now, or plug in the charger.") : (Reserve.about ? Tr.tr("About %1 to save your work.") : Tr.tr("%1 to save your work.")).arg(Reserve.timeText), "battery_android_alert", Toast.Warning, 12000);
        }
    }

    Timer {
        id: gone

        interval: 12000
        onTriggered: root.telling = false
    }

    // For scripts and tests: what everybody is shown now
    InternalIpc.Handler {
        function status(): string {
            return JSON.stringify({ percent: Reserve.percent, real: Reserve.realPercent, held: Reserve.held, on: Reserve.on, seconds: Reserve.shownSeconds, about: Reserve.about, ending: Reserve.endsIn, panel: Reserve.panel });
        }

        // The small panel
        function open(): void {
            if (Reserve.on)
                Reserve.togglePanel(root.mainScreen, Reserve.panelEdge);
        }

        target: "reserve"
    }

    OpenedPart {
        asked: Reserve.on || Reserve.ending
        file: Qt.resolvedUrl("ReserveWindows.qml")
        given: ({ host: root })
    }
}
