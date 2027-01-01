// SPDX-License-Identifier: GPL-3.0-or-later
// The hand on the mouse that is not there: goes the way the keys say, slow at first, and presses.
// New: looked at xkb's AccelPointer (libX11), whose slow start and fast end are the same idea.
import QtQuick
import Quickshell
import Caelestia.Keyboard
import Caelestia.Services

Scope {
    id: root

    readonly property var buttons: ({ left: VirtualPointer.Left, middle: VirtualPointer.Middle, right: VirtualPointer.Right })
    readonly property var paces: ({ slow: 0.3, usual: 1, fast: 2.5 })
    readonly property real firstSpeed: 60
    readonly property real lastSpeed: 1500
    readonly property real calmFor: 0.25
    readonly property real fastAfter: 1.75

    property point way: Qt.point(0, 0)
    property string pace: "usual"
    property string button: "left"
    property bool holding: false
    property real began: 0
    property real stepped: 0

    function speedAfter(seconds: real): real {
        const grown = Math.max(0, Math.min(1, (seconds - root.calmFor) / (root.fastAfter - root.calmFor)));
        return root.firstSpeed + (root.lastSpeed - root.firstSpeed) * grown * grown;
    }

    function go(x: int, y: int, pace: string): void {
        const rested = !steps.running;
        root.way = Qt.point(x, y);
        root.pace = pace;
        if (rested)
            root.began = root.stepped = Date.now();
    }

    function step(): void {
        const now = Date.now();
        const far = root.speedAfter((now - root.began) / 1000) * root.paces[root.pace] * (now - root.stepped) / 1000 / Math.hypot(root.way.x, root.way.y);
        root.stepped = now;
        pointer.move(root.way.x * far, root.way.y * far);
    }

    function click(): void {
        root.letGo();
        pointer.press(root.buttons[root.button]);
        pointer.releaseAll();
    }

    function letGo(): void {
        pointer.releaseAll();
        root.holding = false;
    }

    function act(what: string): void {
        if (SessionManager.locked)
            return;
        if (what in root.buttons) {
            root.button = what;
        } else if (what === "click") {
            root.click();
        } else if (what === "double") {
            root.click();
            root.click();
        } else if (what === "hold") {
            pointer.press(root.buttons[root.button]);
            root.holding = true;
        } else if (what === "drop") {
            root.letGo();
        }
    }

    function rest(): void {
        root.go(0, 0, "usual");
        root.letGo();
        root.button = "left";
    }

    Component.onCompleted: Hypr.extras.message(`eval require("hyprland.pointer_keys").tell()`)

    VirtualPointer {
        id: pointer
    }

    Timer {
        id: steps

        interval: 8
        repeat: true
        running: root.way.x !== 0 || root.way.y !== 0
        onTriggered: root.step()
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            root.rest();
        }

        function onResumed(): void {
            root.rest();
        }
    }
}
