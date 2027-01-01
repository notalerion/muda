// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/bar/windows/Tasks.qml and Tray.qml, which had it both
// Win + T / Win + B: the button chosen with the keyboard, with a frame around it
import QtQuick
import "../../../styles/windows"

Rectangle {
    id: root

    required property var buttons
    required property real rowHeight
    property Item chosen: null
    readonly property int at: root.chosen ? root.buttons().indexOf(root.chosen) : -1
    readonly property Item over: root.chosen

    function start(): bool {
        root.chosen = root.buttons()[0] ?? null;
        return root.chosen !== null;
    }

    function move(by: int): void {
        const all = root.buttons(), n = all.length, at = all.indexOf(root.chosen);
        if (n > 0)
            root.chosen = all[(at + by + n) % n];
    }

    function end(): void {
        root.chosen = null;
    }

    function press(button: Item): void {
        if (root.buttons().includes(button))
            button.clicked();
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
