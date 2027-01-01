pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.I18n
import qs.components.containers
import qs.components.controls
import qs.modules.nexus

StyledWindow {
    id: root

    required property var place
    readonly property point at: root.place.at
    property bool shown: false
    readonly property bool tabs: true

    readonly property var services: SettingsKit.services

    function open(): void {
        root.shown = true;
        menu.expanded = true;
        menu.forceActiveFocus();
    }

    mask: Region {
        width: menu.expanded ? root.width : 0
        height: menu.expanded ? root.height : 0
    }

    name: "desktop-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: menu.expanded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "openwindow")
                menu.expanded = false;
        }
    }

    Item {
        id: spot

        x: root.at.x
        y: root.at.y
    }

    Menu {
        id: menu

        attachTo: spot
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        attachSideX: Menu.Left
        attachSideY: Menu.Top
        thisSideX: root.at.x > root.width - 280 ? Menu.Right : Menu.Left
        thisSideY: root.at.y > root.height / 2 ? Menu.Bottom : Menu.Top
        active: null
        items: [
            MenuItem {
                text: Tr.tr("Wallpaper")
                icon: "wallpaper"
                onClicked: root.services?.session.openSettings("wallpaper")
            },
            MenuItem {
                text: Tr.tr("Edit widgets")
                icon: "widgets"
                onClicked: root.services?.widgets?.engine?.arrange(true)
            },
            MenuItem {
                text: Tr.tr("Display settings")
                icon: "monitor"
                onClicked: root.services?.session.openSettings("display")
            },
            MenuItem {
                text: Tr.tr("Settings")
                icon: "settings"
                onClicked: root.services?.session.openSettings("")
            },
            MenuItem {
                text: Tr.tr("Open in terminal")
                icon: "terminal"
                onClicked: root.services?.session.execApp("terminal")
            }
        ]
        onOpacityChanged: {
            if (root.shown && !menu.expanded && menu.opacity === 0)
                Qt.callLater(() => root.place.asked = false);
        }
        Component.onCompleted: root.open()
    }
}
