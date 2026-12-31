// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/TaskViewButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

AppButton {
    id: root

    plate: Boolean(root.options?.get("plateSystem"))

    iconName: "task-view"
    separateLightDark: true
    slot: "taskView"
    tip: root.services.i18n.tr("Task View")
}
