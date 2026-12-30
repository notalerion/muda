// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia
import Caelestia.I18n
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

    function screenOf(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0] ?? null;
    }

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

    // Takes no keys: somebody is typing right now
    LazyLoader {
        active: root.telling && Reserve.panel === "" && !Reserve.ending

        PanelWindow {
            screen: root.screenOf(root.mainScreen)
            anchors {
                right: !Look.nothing
                bottom: !Look.nothing
                top: Look.nothing
            }
            margins {
                right: 12
                bottom: 12
                top: 14
            }
            implicitWidth: told.width
            implicitHeight: told.height
            color: "transparent"
            exclusiveZone: 0 // no window moves for it
            WlrLayershell.namespace: "muda-reserve"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            ReserveCard {
                id: told

                kind: "told"
                onClosed: root.telling = false
                onMore: {
                    root.telling = false;
                    Reserve.togglePanel(root.mainScreen, Reserve.panelEdge);
                }
            }
        }
    }

    LazyLoader {
        active: Reserve.panel !== "" && !Look.own

        PanelWindow {
            id: panel

            readonly property string edge: Reserve.panelEdge

            screen: root.screenOf(Reserve.panel)
            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }
            color: "transparent"
            WlrLayershell.namespace: "muda-reserve-panel"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            MouseArea {
                anchors.fill: parent
                onPressed: Reserve.panel = ""
            }

            ReserveCard {
                kind: "panel"
                x: panel.edge === "left" ? 12 : parent.width - width - 12
                y: panel.edge === "top" ? 12 : parent.height - height - 12
                focus: true
                Keys.onEscapePressed: Reserve.panel = ""
                onClosed: Reserve.panel = ""
            }
        }
    }

    // The last minute, on every screen: nobody may miss it. The place to save stays free
    Variants {
        model: Reserve.ending ? Quickshell.screens : []

        PanelWindow {
            required property ShellScreen modelData

            screen: modelData
            anchors.top: true
            margins.top: 24
            implicitWidth: last.width
            implicitHeight: last.height
            color: "transparent"
            exclusiveZone: 0 // no window moves for it
            WlrLayershell.namespace: "muda-reserve"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            ReserveCard {
                id: last

                kind: "end"
            }
        }
    }
}
