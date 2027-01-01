// SPDX-License-Identifier: GPL-3.0-or-later
// Menu of a window, opened with the right button on its title bar. The compositor sends
// "window.menu ADDRESS,X,Y,MAXIMIZED,HAS_ALL_KEYS" (hypr/hyprland/window_menu.lua).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var services
    required property var bus
    property string address: ""
    property bool maximized: false
    property bool hasAllKeys: false

    signal dismissed()

    function show(request: string): void {
        const parts = request.split(",");
        const x = Number(parts[1]) - root.screen.x;
        const y = Number(parts[2]) - root.screen.y;
        if (parts.length !== 5 || !(x >= 0 && y >= 0 && x < root.screen.width && y < root.screen.height))
            return;
        root.address = parts[0];
        root.maximized = parts[3] === "1";
        root.hasAllKeys = parts[4] === "1";
        // The menu keeps room for its shadow around itself
        menu.x = x - menu.margins;
        menu.y = y - menu.margins;
        root.visible = true;
        menu.open();
    }

    function close(): void {
        menu.close();
        root.visible = false;
        root.dismissed();
    }

    visible: false
    color: "transparent"
    exclusiveZone: 0

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-titlebar-menu-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: root.bus

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic.startsWith("window.menu "))
                root.show(topic.slice("window.menu ".length));
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked)
                root.close();
        }
    }

    Backdrop {
        screen: root.screen
        bus: root.bus
        slot: "titlebar-menu"
        wholeScreen: true
        open: root.visible
        onPressed: root.close()
    }

    Item {
        anchors.fill: parent

        WMenu {
            id: menu

            downDirection: true
            hasIcons: true
            onClosed: {
                root.visible = false;
                root.dismissed();
            }

            WMenuItem {
                enabled: root.maximized
                icon.name: "caption-restore"
                text: root.services.i18n.tr("Restore")
                onTriggered: root.services.wm.toggleMaximizeWindow(root.address)
            }

            WMenuItem {
                icon.name: "caption-minimize"
                text: root.services.i18n.tr("Minimize")
                onTriggered: root.services.wm.minimizeWindow(root.address)
            }

            WMenuItem {
                enabled: !root.maximized
                icon.name: "caption-maximize"
                text: root.services.i18n.tr("Maximize")
                onTriggered: root.services.wm.toggleMaximizeWindow(root.address)
            }

            WMenuSeparator {}

            WMenuItem {
                icon.name: "keyboard"
                text: root.hasAllKeys ? root.services.i18n.tr("Take the keys back") : root.services.i18n.tr("Give it all keys")
                onTriggered: root.services.allKeys.give(root.address, !root.hasAllKeys)
            }

            WMenuSeparator {}

            WMenuItem {
                icon.name: "caption-close"
                text: root.services.i18n.tr("Close")
                onTriggered: root.services.wm.closeWindow(root.address)
            }
        }
    }
}
