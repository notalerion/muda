// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at roomLight.qml beside this; the one clock that moves the light softly is here, for both
// The built-in screen has one brightness on the charger and one on the battery, once that is switched on
import QtQuick
import Quickshell
import qs.services
import "displays.js" as Screens

Scope {
    id: root

    required property var roomLight
    required property var displays

    readonly property var monitor: Brightness.panel
    readonly property var screen: root.displays.list.find(s => Screens.isPanel(s.name)) ?? null
    readonly property bool canRemember: Power.hasBattery && Boolean(root.monitor?.known)
    readonly property bool canSlow: Power.hasBattery && root.screen !== null && Screens.calmRate(root.screen, root.screen.modes, root.displays.ownRate(root.screen)) > 0
    readonly property bool remembers: ChargerSide.remembers
    readonly property bool slower: ChargerSide.slower

    readonly property real darkest: 0.05
    readonly property bool roomLeads: root.roomLight.there && root.roomLight.on
    readonly property bool heldDown: Reserve.on || Holds.by("reserve").some(thing => thing.startsWith("backlight "))
    readonly property bool counts: root.remembers && ChargerSide.side !== "" && root.canRemember && !root.heldDown
    readonly property bool due: root.counts && ChargerSide.reached !== ChargerSide.side && Power.screensOn && !Power.dimmed
    readonly property real wanted: root.roomLeads ? NaN : ChargerSide.levelOf(ChargerSide.side)
    readonly property int left: root.roomLeads ? root.roomLight.left : root.due && !isNaN(root.wanted) ? Math.round(Math.max(root.darkest, Math.min(1, root.wanted)) * 100) - Math.round(root.monitor.brightness * 100) : 0
    readonly property bool arrived: root.due && (root.roomLeads || root.left === 0)

    function setRemembers(on: bool): void {
        ChargerSide.setRemembers(on);
        if (on && root.counts && !root.roomLeads)
            ChargerSide.keepLevel(root.monitor.brightness);
    }

    function setSlower(on: bool): void {
        ChargerSide.setSlower(on);
    }

    function leads(screenName: string): bool {
        return root.remembers && ChargerSide.side !== "" && screenName === root.monitor?.modelData.name;
    }

    onArrivedChanged: Qt.callLater(() => {
        if (root.arrived)
            ChargerSide.reach(ChargerSide.side);
    })

    Timer {
        interval: 100
        repeat: true
        running: root.left !== 0
        onTriggered: {
            if (!root.roomLeads)
                ChargerSide.reach("");
            const step = Math.sign(root.left) * (root.roomLeads ? 1 : Math.ceil(Math.abs(root.left) / 8));
            root.monitor.follow((Math.round(root.monitor.brightness * 100) + step) / 100);
        }
    }

    Connections {
        target: root.monitor

        function onChosen(level: real): void {
            if (root.counts && !root.roomLeads)
                ChargerSide.keepLevel(level);
        }
    }
}
