// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// A window in the small picture of its desktop, `stage`, at its place there. What a style puts inside lies over the picture.
import QtQuick
import Quickshell

Item {
    id: root

    required property var window
    required property Item stage
    property size usualScreen: Qt.size(1920, 1080)
    property size smallest: Qt.size(18, 12)
    property alias shown: picture.shown
    property alias live: picture.live
    readonly property alias hasContent: picture.hasContent

    readonly property ShellScreen home: Quickshell.screens.find(s => s.name === String(root.window?.monitor ?? "")) ?? null
    readonly property rect ground: Qt.rect(root.home?.x ?? 0, root.home?.y ?? 0, Math.max(1, root.home?.width ?? root.usualScreen.width), Math.max(1, root.home?.height ?? root.usualScreen.height))
    readonly property real by: Math.min(root.stage.width / root.ground.width, root.stage.height / root.ground.height)

    x: Math.round(((Number(root.window?.x) || 0) - root.ground.x) * root.by)
    y: Math.round(((Number(root.window?.y) || 0) - root.ground.y) * root.by)
    width: Math.max(root.smallest.width, Math.round((Number(root.window?.width) || 320) * root.by))
    height: Math.max(root.smallest.height, Math.round((Number(root.window?.height) || 200) * root.by))

    WindowPicture {
        id: picture

        anchors.fill: parent
        window: root.window
    }
}
