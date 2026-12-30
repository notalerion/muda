// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Color picker")
    hasStatusText: false
    toggled: false
    icon: "eyedropper"
    tooltipText: root.tr("Color picker")
    mainAction: () => {
        root.bus?.close("quickSettings", root.screenName);
        delayedTimer.start();
    }

    Timer {
        id: delayedTimer

        interval: 250
        repeat: false
        onTriggered: root.services?.capture?.colorPicker()
    }
}
