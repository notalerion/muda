// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the Surface.qml of each slot of windows
import QtQuick
import qs.pieces

PanelSurface {
    id: root

    readonly property bool barAtBottom: root.services.taskbar?.get("place") !== "top" && root.tokens?.barAtBottom !== false

    style: "windows"

    Skin {
        part: root
    }
}
