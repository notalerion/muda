// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.components.controls
import qs.modules.nexus

Item {
    id: root

    required property Item search
    required property ScreenState screenState

    readonly property var signs: ({ open: "open_in_new", action: "chevron_right", strong: "bolt", favourite: "keep", key: "keyboard_command_key", properties: "info", uninstall: "delete" })
    property var entries: []

    function popup(appId: string, item: Item, x: real, y: real): void {
        root.entries = SettingsKit.services?.apps?.menu(appId, ["favourite"]) ?? [];
        const window = root.QsWindow.window;
        const inWindow = item.mapToItem(null, x, y);
        const place = item.mapToItem(root.parent, x, y);
        root.x = place.x;
        root.y = place.y;
        menu.thisSideX = inWindow.x > window.width - 280 ? Menu.Right : Menu.Left;
        menu.thisSideY = inWindow.y > window.height / 2 ? Menu.Bottom : Menu.Top;
        menu.active = null;
        menu.expanded = true;
        menu.forceActiveFocus();
    }

    Connections {
        target: root.screenState

        function onLauncherChanged(): void {
            menu.expanded = false;
        }
    }

    Variants {
        id: made

        model: root.entries

        MenuItem {
            required property var modelData

            text: modelData.text
            icon: modelData.on ? "keep_off" : root.signs[modelData.id]
            onClicked: {
                if (modelData.leaves)
                    root.screenState.launcher = false;
                modelData.run();
            }
        }
    }

    Menu {
        id: menu

        attachTo: root
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        attachSideX: Menu.Left
        attachSideY: Menu.Top
        items: made.instances
        active: null
        onExpandedChanged: {
            if (!menu.expanded && root.screenState.launcher)
                root.search.forceActiveFocus();
        }
    }
}
