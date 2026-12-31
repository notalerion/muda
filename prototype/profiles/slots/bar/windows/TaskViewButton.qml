// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/TaskViewButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

AppButton {
    id: root

    plate: Boolean(root.options?.get("plateSystem"))

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    iconName: "task-view"
    separateLightDark: true
    checked: root.openSlot === "taskView"

    onHoveredChanged: root.bus.emit("slot.soon", root.screenName, { slot: "taskView", soon: root.hovered })
    onClicked: root.bus.toggle("taskView", root.screenName)

    BarToolTip {
        barAtBottom: root.barAtBottom
        text: root.services.i18n.tr("Task View")
        extraVisibleCondition: root.shouldShowTooltip && !root.checked
    }
}
