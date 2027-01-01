// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/{layouts,magnifier}, where each style had its own
// A panel that goes by itself when the pointer is not on it; a new `sign` gives it its time again.
import QtQuick

Timer {
    id: root

    required property PanelSurface panel
    required property bool hovered
    property var sign: null

    running: root.panel.open && !root.hovered
    onTriggered: root.panel.dismiss()
    onSignChanged: {
        if (root.running)
            root.restart();
    }
}
