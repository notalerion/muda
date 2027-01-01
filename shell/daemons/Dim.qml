pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.utils

// Darker screens shortly before they go off. A built-in panel turns its light down, which
// saves power; its level before is in a file, so a shell that fell meanwhile turns it up again at its next start.
// Other screens get a dark layer: their own brightness is slow to change.
Scope {
    id: root

    required property bool active

    property bool lowered: false
    readonly property var panel: Brightness.panel
    readonly property bool leftDark: kept.settled && kept.stored.level > 0 && !root.lowered && Boolean(root.panel?.known)

    function restoreLeftDark(): void {
        if (!root.leftDark)
            return;
        if (root.panel.brightness < 0.15)
            root.panel.follow(kept.stored.level);
        kept.change({ level: undefined });
    }

    onLeftDarkChanged: {
        if (root.leftDark)
            Qt.callLater(root.restoreLeftDark);
    }

    Kept {
        id: kept

        name: "dimmed"
        folder: Paths.state
    }

    onActiveChanged: {
        if (active && panel && panel.brightness > 0.1) {
            lowered = true;
            kept.change({ level: panel.brightness });
            Quickshell.execDetached(["brightnessctl", "--class=backlight", "-s", "set", "10%"]);
        } else if (!active && lowered) {
            kept.change({ level: undefined });
            lowered = false;
            Quickshell.execDetached(["brightnessctl", "--class=backlight", "-r"]);
        }
    }

    Variants {
        model: root.active ? Quickshell.screens.filter(s => s.name !== root.panel?.modelData?.name) : []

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
