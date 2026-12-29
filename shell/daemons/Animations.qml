import QtQuick
import Quickshell
import Caelestia.Config
import qs.services

// Animations switched off in the settings are off for windows too, not only in the shell
Scope {
    id: root

    readonly property bool off: GlobalConfig.appearance.anim.durations.scale <= 0

    function apply(): void {
        Hypr.extras.applyOptions({
            "animations:enabled": off ? 0 : 1
        });
    }

    Component.onCompleted: {
        if (off)
            apply();
    }
    onOffChanged: apply()

    Connections {
        function onConfigReloaded(): void {
            if (root.off)
                root.apply();
        }

        target: Hypr
    }
}
