// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/WaffleStartMenu.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

WPanel {
    id: root

    readonly property bool leftAlignApps: root.services.taskbar?.get("alignment") === "left" || Boolean(root.tokens?.leftAlignApps ?? false)
    readonly property int barOffset: Number(root.tokens?.offset ?? 12)
    readonly property int phoneWidth: 280
    readonly property int menuWidth: Math.max(260, Math.min(Number(root.tokens?.width ?? 640), root.width - 20))
    readonly property int menuHeight: Math.max(260, Math.min(Number(root.tokens?.height ?? 620), root.height - root.barOffset - 16))
    readonly property bool phoneWanted: Boolean(root.services.near?.beside) && root.menuWidth + root.phoneWidth + 32 <= root.width

    slot: "launcher"
    keep: true

    view: PanelView {
        id: picture

        // The window ends at the taskbar, so the menu comes up from behind it
        readonly property real below: (1 - way.progress) * (root.barAtBottom ? 1 : -1) * (menu.height + root.barOffset)

        motion: way
        firstFocus: menu.searchInput
        onOpening: {
            if (way.progress === 0)
                menu.resetForOpen();
        }

        PanelMotion {
            id: way

            solid: true
            onClosed: menu.resetForClose()
        }

        // The phone beside the menu, both in the middle together; only built when switched on in Settings
        Loader {
            active: root.phoneWanted
            visible: active
            width: root.phoneWidth
            height: menu.height
            x: menu.x + menu.width + 8
            y: menu.y

            sourceComponent: StartPhone {
                shown: root.phoneWanted && root.open
                services: root.services
                opacity: way.fade
                transform: Translate {
                    y: picture.below
                }
                onLeave: root.dismiss()
            }
        }

        StartMenuContent {
            id: menu

            width: root.menuWidth
            height: root.menuHeight
            x: root.leftAlignApps ? 12 : Math.round((root.width - menu.width - (root.phoneWanted ? root.phoneWidth + 8 : 0)) / 2)
            y: root.barAtBottom ? Math.max(12, root.height - menu.height - root.barOffset) : Math.min(root.barOffset, Math.max(12, root.height - menu.height - 12))
            enabled: root.open
            services: root.services
            panelActive: root.visible
            onLeave: root.dismiss()
            opacity: way.fade
            transform: Translate {
                y: picture.below
            }

            MouseArea {
                z: -1
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }
        }
    }
}
