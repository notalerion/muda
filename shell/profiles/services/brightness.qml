pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    property bool active: false

    signal levelChanged(screenName: string)

    // Forward brightness changes from any source (keys, IPC, setLevel) to services.brightness.levelChanged.
    Variants {
        model: root.active ? Brightness.monitors : []

        Scope {
            id: brightWatch

            required property var modelData

            Connections {
                target: brightWatch.modelData

                function onBrightnessChanged(): void {
                    root.levelChanged(brightWatch.modelData.modelData ? brightWatch.modelData.modelData.name : "");
                }
            }
        }
    }

    function levelFor(screenName) {
        const mon = Brightness.getMonitor(screenName || "active");
        return mon && isFinite(mon.brightness) ? mon.brightness : 1.0;
    }

    // False when nothing can change the light of this screen: a monitor without DDC on a PC without
    // a backlight. brightnessctl answers "0 0" there, so its level is not a number
    function canSet(screenName) {
        const mon = Brightness.getMonitor(screenName || "active");
        return Boolean(mon) && isFinite(mon.brightness) && (mon.isDdc || mon.isAppleDisplay || /^(eDP|LVDS|DSI)/.test(mon.modelData.name));
    }

    function setLevel(screenName, v) {
        const mon = Brightness.getMonitor(screenName || "active");
        if (mon)
            mon.setBrightness(Number(v) || 0);
    }

    // A notch of the wheel: 5 % up (1) or down (-1), never to fully dark. A monitor that is still busy has the last wish waiting
    function turn(screenName, d) {
        const mon = Brightness.getMonitor(screenName || "active");
        if (!mon || !root.canSet(screenName))
            return;
        const at = isFinite(mon.queuedBrightness) ? mon.queuedBrightness : mon.brightness;
        mon.setBrightness(Math.max(Math.min(at, 0.05), at + d * 0.05));
    }
}
