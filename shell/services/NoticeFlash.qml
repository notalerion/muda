// SPDX-License-Identifier: GPL-3.0-or-later
// A notice for the eyes. One rise and fall takes a second and nothing begins another meanwhile, so it stays far below
// three flashes in a second: https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html
// New: looked at FindPointer.qml and at the flash of GNOME (visual-bell: only for the bell, no colour, no limit)
pragma Singleton

import QtQuick
import Quickshell
import qs.utils

Singleton {
    id: root

    // "off", "edge" or "whole"
    readonly property string how: ["edge", "whole"].includes(kept.values.how) ? kept.values.how : "off"
    readonly property string colour: /^#[0-9a-f]{6}$/i.test(kept.values.colour) ? kept.values.colour : kept.standards.colour
    readonly property var colours: ["#ffd60a", "#ffffff", "#ff8a1f", "#3ddc84", "#3d9bff", "#d56bff"]
    readonly property bool still: Saver.motion === 0
    // The screen is shared or recorded
    property bool watched: false
    readonly property bool showing: pulse.running
    property real level: 0

    function setHow(how: string): void {
        kept.change({ how });
    }

    function setColour(colour: string): void {
        kept.change({ colour });
    }

    function came(): void {
        if (root.how !== "off" && !root.watched)
            root.show();
    }

    function show(): void {
        if (!pulse.running)
            pulse.start();
    }

    SequentialAnimation {
        id: pulse

        NumberAnimation {
            target: root
            property: "level"
            from: 0
            to: 1
            duration: root.still ? 0 : 400
            easing.type: Easing.InOutSine
        }
        PauseAnimation {
            duration: root.still ? 1000 : 100
        }
        NumberAnimation {
            target: root
            property: "level"
            to: 0
            duration: root.still ? 0 : 500
            easing.type: Easing.InOutSine
        }
    }

    Kept {
        id: kept

        name: "notice-flash"
        standards: ({ how: "off", colour: "#ffd60a" })
    }
}
