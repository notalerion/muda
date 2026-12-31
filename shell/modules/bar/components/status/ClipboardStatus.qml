// SPDX-License-Identifier: GPL-3.0-or-later
// Click: the clipboard history, opened by profiles/SmallTools.qml. Right click: its menu, to clear or pause it
import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.modules.nexus
import qs.services

MaterialIcon {
    id: root

    required property color colour
    readonly property var past: SettingsKit.services?.clipboard ?? null

    function ask(menu: bool): void {
        const screen = root.QsWindow.window?.screen;
        const y = root.mapToItem(null, root.width / 2, root.height / 2).y;
        if (screen)
            root.past?.asked(screen.name, { x: Tokens.sizes.bar.innerWidth + 24, y: y, side: "left", menu: menu });
    }

    visible: Boolean(root.past?.available) && Boolean(SettingsKit.services?.taskbar.get("clipboard"))
    text: "content_paste"
    fontStyle: Tokens.font.icon.medium
    color: root.colour
    opacity: root.past?.paused ? 0.5 : 1

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "toggle" && text === "clipboard" && Hypr.focusedMonitor?.name === root.QsWindow.window?.screen?.name)
                root.ask(false);
        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => root.ask(mouse.button === Qt.RightButton)
    }
}
