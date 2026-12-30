// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var spot: root.services?.hotspot ?? null

    name: root.services?.i18n ? root.services.i18n.tr("Mobile hotspot") : "Mobile hotspot"
    icon: "hotspot"
    available: Boolean(root.spot?.available && root.spot?.radio)
    toggled: Boolean(root.spot?.on)
    mainAction: () => {
        // It would cut the Wi-Fi in use: the page says that before
        if (root.spot?.leaves) {
            root.bus?.close("quickSettings", root.screenName);
            root.services.session.openSettings("hotspot");
        } else {
            root.spot?.setOn(!root.toggled);
        }
    }
}
