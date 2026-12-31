// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/SearchButton.qml), GPL-3.0.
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

    iconName: "system-search"
    separateLightDark: true

    onClicked: {
        const opening = root.openSlot !== "launcher";
        root.bus.toggle("launcher", root.screenName);
        if (opening)
            root.bus.emit("launcher.focusSearch", root.screenName, null);
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        text: root.services.i18n.tr("Search")
        extraVisibleCondition: root.shouldShowTooltip && !root.checked
    }
}
