// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/bar/windows/Tasks.qml and Tray.qml, which had it both
// Win + T / Win + B: the button chosen with the keyboard, with a frame around it
import QtQuick
import "../../../styles/windows"

Rectangle {
    id: root

    required property var buttons
    required property real rowHeight
    property int at: -1
    readonly property Item over: root.at < 0 ? null : root.buttons()[root.at] ?? null

    function start(): bool {
        root.at = root.buttons().length > 0 ? 0 : -1;
        return root.at >= 0;
    }

    function move(by: int): void {
        const n = root.buttons().length;
        if (n > 0)
            root.at = (root.at + by + n) % n;
    }

    function end(): void {
        root.at = -1;
    }

    function press(at: int): void {
        root.buttons()[at]?.clicked();
    }

    visible: root.over !== null
    x: (root.over?.x ?? 0) + 1
    y: 4
    z: 5
    width: (root.over?.width ?? 0) - 2
    height: root.rowHeight - 8
    color: "transparent"
    radius: Looks.radius.medium
    border {
        width: 2
        color: Looks.colors.fg
    }
}
