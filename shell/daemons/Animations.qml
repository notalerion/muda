import QtQuick
import Quickshell
import qs.services

// Animations switched off in the settings are off for windows too, not only in the shell
Scope {
    id: root

    readonly property real scale: Saver.motion

    function apply(): void {
        Hypr.extras.applyOptions({
            "animations:enabled": root.scale > 0
        });
        if (root.scale > 0)
            Hypr.extras.message(`eval require("hyprland.animations").set_speed(${root.scale})`);
    }

    Component.onCompleted: {
        if (scale !== 1)
            apply();
    }
    onScaleChanged: apply()

    Connections {
        function onConfigReloaded(): void {
            if (root.scale !== 1)
                root.apply();
        }

        target: Hypr
    }
}
