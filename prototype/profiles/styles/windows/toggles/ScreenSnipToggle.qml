// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Screen snip")
    hasStatusText: false
    toggled: false
    icon: "cut"
    tooltipText: root.tr("Screen snip")
    mainAction: () => {
        root.bus?.close("quickSettings", root.screenName);
        delayedTimer.start();
    }

    Timer {
        id: delayedTimer

        interval: 250
        repeat: false
        onTriggered: root.services?.capture?.screenshot("region")
    }
}
