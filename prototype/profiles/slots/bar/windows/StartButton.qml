// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/StartButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

AppButton {
    id: root

    plate: false

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    iconName: "start-here"
    springBack: true
    checked: root.openSlot === "launcher"

    onClicked: root.bus.toggle("launcher", root.screenName)

    altAction: () => {
        contextMenu.toggle();
    }

    // Win+X
    Connections {
        target: root.bus

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic === `start.menu ${root.screenName}`)
                root.altAction();
        }
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        text: root.services.i18n.tr("Start")
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active
    }

    BarMenu {
        id: contextMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: [
            {
                iconName: "app-generic",
                text: root.services.i18n.tr("Terminal"),
                action: () => root.services.session.execApp("terminal")
            },
            {
                iconName: "open",
                text: root.services.i18n.tr("File Explorer"),
                action: () => root.services.session.execApp("explorer")
            },
            {
                iconName: "desktop",
                text: root.services.i18n.tr("Task Manager"),
                action: () => root.services.session.execApp("taskManager")
            },
            {
                iconName: "settings",
                text: root.services.i18n.tr("Settings"),
                action: () => root.services.session.execApp("settings")
            },
            { type: "separator" },
            {
                iconName: "search",
                text: root.services.i18n.tr("Search"),
                action: () => {
                    root.bus.open("launcher", root.screenName);
                    root.bus.emit("launcher.focusSearch", root.screenName, null);
                }
            },
            {
                iconName: "power",
                text: root.services.i18n.tr("Power"),
                action: () => root.bus.toggle("power", root.screenName)
            }
        ]
    }
}
