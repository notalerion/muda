// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/profiles/services/wallpaper.qml, where it stood for all styles
// The wallpaper as tools/mica-bake paints it for windows: made once for each picture, mode and kind, one after the other
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var wall: Looks.services?.wallpaper ?? null
    property var made: ({})
    property var wanted: []

    function of(screenName: string, mode: string, kind: string): string {
        const picture = root.wall?.stillOf(root.wall.forScreen(screenName)) ?? "";
        if (picture === "")
            return "";
        const key = JSON.stringify(["--wallpaper", picture, "--mode", mode, "--kind", kind]);
        if (root.made[key] === undefined && baker.key !== key && !root.wanted.includes(key)) {
            root.wanted.push(key);
            Qt.callLater(root.bake);
        }
        return root.made[key] ?? "";
    }

    function bake(): void {
        if (baker.running || root.wanted.length === 0)
            return;
        baker.key = root.wanted.shift();
        baker.said = "";
        baker.command = ["sh", "-c", 'p=$1; s=$2; shift 2; if [ -x "$p" ]; then BLOOD_THREADS=1 exec "$p" mica "$@"; fi; exec python3 "$s" "$@"', "sh", Quickshell.shellPath("../build/plugins/muda-pulse"), Quickshell.shellPath("../tools/mica-bake"), "--width", "1920", "--height", "1080", ...JSON.parse(baker.key)];
        baker.running = true;
    }

    Process {
        id: baker

        property string key: ""
        property string said: ""

        stdout: SplitParser {
            onRead: line => baker.said = line.trim()
        }
        onExited: {
            root.made = Object.assign({}, root.made, { [baker.key]: baker.said ? `file://${baker.said}` : "" });
            baker.key = "";
            Qt.callLater(root.bake);
        }
    }
}
