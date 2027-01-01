// SPDX-License-Identifier: GPL-3.0-or-later
// One picture of something longer than the screen. The person scrolls, plugins/muda-core/src/long_picture joins what it sees;
// shell/modules/overlays/LongPictureCard.qml finds its place beside the part and starts it.
// From: https://github.com/jswysnemc/wayscrollshot
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Scope {
    id: root

    readonly property size smallest: Qt.size(120, 200)
    // { area, edit } as it was marked, null when nothing is taken
    property var wanted: null
    readonly property bool running: root.wanted !== null
    property int rows: 0
    // "still", "growing", "lost", "full"; "saving" once it was ended
    property string state: "still"
    property bool unsure: false

    signal taken(file: string, area: rect, edit: bool, unsure: bool)
    signal failed

    function ask(area: rect, edit: bool): void {
        if (root.running || joiner.running)
            return;
        root.rows = 0;
        root.state = "still";
        root.unsure = false;
        root.wanted = { area, edit };
    }

    function begin(area: rect): void {
        if (!root.running || joiner.running)
            return;
        joiner.file = `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-long-${Date.now()}.ppm`;
        joiner.saved = false;
        joiner.command = [Paths.core, "long-picture", `${area.x},${area.y} ${area.width}x${area.height}`, joiner.file];
        joiner.running = true;
    }

    function finish(): void {
        if (!joiner.running || root.state === "saving" || root.state === "full")
            return;
        root.state = "saving";
        joiner.write("done\n");
    }

    function drop(): void {
        if (root.state === "saving" || root.state === "full")
            return;
        root.wanted = null;
        joiner.running = false;
    }

    function hear(said: var): void {
        if (said.saved === true)
            joiner.saved = true;
        if (said.rows === undefined)
            return;
        root.rows = said.rows;
        root.unsure = said.unsure;
        if (root.state !== "saving")
            root.state = said.state;
    }

    function end(): void {
        const wanted = root.wanted;
        root.wanted = null;
        if (wanted && joiner.saved)
            root.taken(joiner.file, wanted.area, wanted.edit, root.unsure);
        else if (wanted)
            root.failed();
    }

    Process {
        id: joiner

        property string file
        property bool saved: false

        stdinEnabled: true
        stdout: SplitParser {
            onRead: text => root.hear(JSON.parse(text))
        }
        onRunningChanged: {
            if (!joiner.running)
                root.end();
        }
    }
}
