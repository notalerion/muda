// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// For a button whose first press only asks: `if (again.press()) ...`, and `sure` while it asks
Timer {
    id: root

    // What the question is about: when it changes, it is asked again
    property var about: null
    property bool sure: false
    property real pressedAt: 0

    // A double click and a key held down are one press
    function press(): bool {
        const now = Date.now(), early = now - root.pressedAt < 400, was = root.sure;
        root.pressedAt = now;
        if (was && early)
            return false;
        root.sure = !was;
        return was;
    }

    interval: 6000
    running: root.sure
    onAboutChanged: root.sure = false
    onTriggered: root.sure = false
}
