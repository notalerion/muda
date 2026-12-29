pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Darker screens shortly before they go off. A built-in panel turns its light down, which
// saves power; brightnessctl keeps the old value, so it is found again even after a crash.
// Other screens get a dark layer: their own brightness is slow to change.
Scope {
    id: root

    required property bool active

    function isPanel(name: string): bool {
        return /^(eDP|LVDS|DSI)/.test(name);
    }

    property bool lowered: false

    onActiveChanged: {
        const panel = Brightness.monitors.find(m => isPanel(m.modelData.name));
        if (active && panel && panel.brightness > 0.1) {
            lowered = true;
            Quickshell.execDetached(["brightnessctl", "--class=backlight", "-s", "set", "10%"]);
        } else if (!active && lowered) {
            lowered = false;
            Quickshell.execDetached(["brightnessctl", "--class=backlight", "-r"]);
        }
    }

    Variants {
        model: root.active ? Quickshell.screens.filter(s => !root.isPanel(s.name)) : []

        PanelWindow {
            required property ShellScreen modelData

            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "#a0000000"
            mask: Region {}
            WlrLayershell.namespace: "caelestia-dim"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        }
    }
}
