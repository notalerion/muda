// SPDX-License-Identifier: GPL-3.0-or-later
// cava listens only while the widget is seen and something plays
import QtQuick
import Quickshell.Io
import "../kit"

Item {
    id: root

    property var w
    readonly property int count: 48
    readonly property string shape: root.w.settings.shape ?? "up"
    readonly property bool wanted: root.w.live && (root.w.trial || Boolean(root.w.services.media?.playing))
    property var levels: []

    onWantedChanged: {
        if (!root.wanted)
            root.levels = [];
        cava.running = root.wanted;
    }
    Component.onCompleted: cava.running = root.wanted

    Process {
        id: cava

        command: ["sh", "-c", `command -v cava >/dev/null || exit 0
f=$(mktemp) || exit 1; trap 'rm -f "$f"' EXIT
printf '[general]\\nbars=${root.count}\\nframerate=30\\nsleep_timer=5\\n[output]\\nmethod=raw\\nchannels=mono\\nraw_target=/dev/stdout\\ndata_format=ascii\\nascii_max_range=100\\n[smoothing]\\nnoise_reduction=70\\n' >"$f"
cava -p "$f" & p=$!; trap 'kill $p; rm -f "$f"' TERM INT; wait $p`]
        stdout: SplitParser {
            onRead: line => root.levels = line.split(";", root.count)
        }
    }

    Ink {
        id: tint

        visible: false
        tone: root.w.settings.tone ?? "white"
    }

    Repeater {
        model: root.count

        delegate: Rectangle {
            required property int index
            readonly property real level: Math.min(1, (Number(root.levels[index]) || 0) / 100)

            x: index * root.width / root.count
            width: root.width / root.count - 5
            height: root.shape === "dots" ? width : Math.max(3, level * root.height)
            y: root.shape === "both" ? (root.height - height) / 2 : root.shape === "dots" ? (root.height - height) * (1 - level) : root.height - height
            radius: root.shape === "up" ? 1 : width / 2
            color: tint.color
        }
    }
}
