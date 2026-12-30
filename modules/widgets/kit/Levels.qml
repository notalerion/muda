// SPDX-License-Identifier: GPL-3.0-or-later
// How loud the sound that plays is, from low to high, 0 to 100. cava listens only while it is `wanted`
import QtQuick
import Quickshell.Io

Process {
    id: root

    property int count: 48
    property bool wanted: false
    property var values: []

    onWantedChanged: {
        if (!root.wanted)
            root.values = [];
        root.running = root.wanted;
    }
    Component.onCompleted: root.running = root.wanted

    command: ["sh", "-c", `command -v cava >/dev/null || exit 0
f=$(mktemp) || exit 1; trap 'rm -f "$f"' EXIT
printf '[general]\\nbars=${root.count}\\nframerate=30\\nsleep_timer=5\\n[output]\\nmethod=raw\\nchannels=mono\\nraw_target=/dev/stdout\\ndata_format=ascii\\nascii_max_range=100\\n[smoothing]\\nnoise_reduction=70\\n' >"$f"
cava -p "$f" & p=$!; trap 'kill $p; rm -f "$f"' TERM INT; wait $p`]
    stdout: SplitParser {
        onRead: line => root.values = line.split(";", root.count)
    }
}
