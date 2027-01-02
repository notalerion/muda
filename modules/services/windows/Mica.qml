// SPDX-License-Identifier: GPL-3.0-or-later
// Backdrop of the window: the wallpaper as tools/mica-bake paints it once and keeps it. Plain colour
// without focus, or when there is no picture, as Windows does.
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property var ui: null
    readonly property string mode: ui?.dark === false ? "light" : "dark"
    readonly property bool wanted: ui?.look.ownGround === false

    onModeChanged: Qt.callLater(root.bake)
    onWantedChanged: Qt.callLater(root.bake)
    Component.onCompleted: Qt.callLater(root.bake)

    function bake(): void {
        if (!root.wanted)
            return;
        baker.command = ["sh", "-c", 'wp=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/wallpaper/path.txt"); if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" mica --wallpaper "$wp" --width 1920 --height 1080 --kind base --mode "$3"; fi; exec python3 "$2" --wallpaper "$wp" --width 1920 --height 1080 --kind base --mode "$3"', "mica", Quickshell.shellPath("../../build/plugins/muda-pulse"), Quickshell.shellPath("../../tools/mica-bake"), root.mode];
        baker.running = true; // while it runs: again when it is done
    }

    color: ui?.base ?? "#202020"
    clip: true

    Process {
        id: baker

        property string asked: ""

        onStarted: asked = root.mode
        onExited: {
            if (asked !== root.mode)
                root.bake();
        }

        stdout: StdioCollector {
            onStreamFinished: {
                picture.source = text.trim().startsWith("/") ? `file://${text.trim()}` : "";
            }
        }
    }

    Image {
        id: picture

        // Wayland does not tell a window its place; the middle, where it opens, is close enough
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: Math.max(root.width, Screen.width)
        height: Math.max(root.height, Screen.height)
        asynchronous: true
        opacity: root.wanted && status === Image.Ready && root.Window.active ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.ui.time(167)
            }
        }
    }
}
