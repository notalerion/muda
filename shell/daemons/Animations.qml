import QtQuick
import Quickshell
import Caelestia.Config
import qs.services

// Animations switched off in the settings are off for windows too, not only in the shell
Scope {
    id: root

    readonly property real scale: GlobalConfig.appearance.anim.durations.scale
    readonly property bool off: scale <= 0

    function apply(): void {
        Hypr.extras.applyOptions({
            "animations:enabled": off ? 0 : 1
        });
        if (!off)
            Hypr.extras.message(`eval require("hyprland.animations").set_speed(${GlobalConfig.appearance.anim.durations.scale})`);
    }

    Component.onCompleted: {
        if (off || scale !== 1)
            apply();
    }
    onScaleChanged: apply()

    Connections {
        function onConfigReloaded(): void {
            if (root.off || root.scale !== 1)
                root.apply();
        }

        target: Hypr
    }
}
