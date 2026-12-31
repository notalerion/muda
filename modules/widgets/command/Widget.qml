// SPDX-License-Identifier: GPL-3.0-or-later
// Runs what the user wrote, with sh, only while it is seen. One that takes longer than 10 s is ended.
import QtQuick
import Quickshell.Io
import "../kit"

Item {
    id: root

    property var w
    readonly property string command: String(root.w.settings.command ?? "").trim()
    readonly property string heading: String(root.w.settings.name ?? "")
    property string answer: ""

    onCommandChanged: {
        root.answer = "";
        again.restart();
    }

    Timer {
        id: again

        running: root.w.live && root.command !== ""
        repeat: true
        triggeredOnStart: true
        interval: Math.max(5, Number(root.w.settings.every) || 60) * 1000
        onTriggered: {
            if (!run.running)
                run.running = true;
        }
    }

    Process {
        id: run

        command: ["bash", "-o", "pipefail", "-c", 'timeout -k 2 10 sh -c "$1" | head -c 16000', "bash", root.command]
        stdout: StdioCollector {
            // Colours of a terminal are not for us
            onStreamFinished: root.answer = text.slice(0, 4000).replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "").trimEnd()
        }
        onExited: code => {
            if (code === 124)
                root.answer = root.w.tr("It took too long");
        }
    }

    Txt {
        anchors.fill: parent
        verticalAlignment: Text.AlignTop
        font.family: "monospace"
        font.pixelSize: 11
        wrapMode: Text.WrapAnywhere
        maximumLineCount: Math.max(1, Math.floor(height / 14))
        text: root.answer
    }

    Empty {
        visible: root.command === ""
        icon: "terminal"
        text: root.w.tr("Write a command in its settings")
    }
}
