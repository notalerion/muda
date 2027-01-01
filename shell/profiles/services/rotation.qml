// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at https://github.com/wisonye/iio-hyprland and at Mutter, which turns only what has a touch screen and is folded over
// The built-in screen turns with the tablet: iio-sensor-proxy says how it is held, displays.qml turns the picture
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services
import qs.utils
import "displays.js" as Screens

Scope {
    id: root

    required property var displays

    readonly property string panel: root.displays.list.find(s => Screens.isPanel(s.name))?.name ?? ""
    // hypr/hyprland/turned.lua: { touch, folded }
    property var fold: ({})
    readonly property bool folded: root.fold.folded === true
    readonly property bool there: sensor.there && root.fold.touch === true && root.panel !== ""
    readonly property bool held: choice.values.held

    // normal, left-up, bottom-up, right-up, or anything else while it lies flat
    property string position: ""
    property bool atOnce: true
    readonly property var transforms: ({ normal: 0, "left-up": 1, "bottom-up": 2, "right-up": 3 })
    readonly property bool mayTurn: root.there && !root.held && root.displays.free && !root.displays.busy && !root.displays.lidClosed
    readonly property bool reads: root.there && !root.held && root.folded && !root.displays.lidClosed
    readonly property int wanted: !root.folded ? -1 : root.transforms[root.position] ?? -2

    function setHeld(on: bool): void {
        choice.change({ held: on });
    }

    function follow(): void {
        if (!root.mayTurn || root.wanted === -2)
            return;
        root.atOnce = false;
        if (root.wanted === -1)
            root.displays.turnBack(root.panel);
        else
            root.displays.turn(root.panel, root.wanted);
    }

    function changed(): void {
        if (root.atOnce)
            Qt.callLater(root.follow);
        else
            carried.restart();
    }

    function heard(line: string): void {
        const said = line.match(/orientation(?: changed)?: ([a-z-]+)/);
        if (said && said[1] in root.transforms)
            root.position = said[1];
    }

    onWantedChanged: root.changed()
    onMayTurnChanged: root.changed()
    onReadsChanged: {
        if (!root.reads)
            root.position = "";
    }

    Timer {
        id: carried

        interval: 500
        onTriggered: root.follow()
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            root.atOnce = true;
        }
    }

    Connections {
        target: root.displays

        function onTurnedByHand(name: string): void {
            if (root.there && name === root.panel)
                root.setHeld(true);
        }
    }

    Sensor {
        id: sensor

        has: "HasAccelerometer"
        option: "--accel"
        looked: root.panel !== ""
        reads: root.reads
        onHeard: line => root.heard(line)
    }

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-fold.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.fold = JSON.parse(text())
        onLoadFailed: root.fold = {}
    }

    Kept {
        id: choice

        name: "rotation"
        standards: ({ held: false })
    }
}
