// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/SearchButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

AppButton {
    id: root

    plate: Boolean(root.options?.get("plateSystem"))

    iconName: "system-search"
    separateLightDark: true

    tip: root.services.i18n.tr("Search")
    press: () => {
        const opening = root.bar.openSlot !== "launcher";
        root.bus.toggle("launcher", root.screenName);
        if (opening)
            root.bus.emit("launcher.focusSearch", root.screenName, null);
    }
}
