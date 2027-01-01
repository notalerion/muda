// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at shell/profiles/services/capture.qml, shell/daemons/PowerControl.qml and shell/services/Leaving.qml
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services

Singleton {
    id: root

    readonly property bool running: Recorder.running
    readonly property bool unfinished: root.running || finish.running
    readonly property string script: Quickshell.shellPath("profiles/services/record.py")

    component Waiting: Timer {
        property var asked: []

        function add(then: var): void {
            asked = [...asked, then];
            start();
        }

        function over(): void {
            stop();
            const waiting = asked;
            asked = [];
            waiting.forEach(then => then());
        }

        onTriggered: over()
    }

    function end(): void {
        finish.running = true;
    }

    // The film takes no picture any more; its file may still be written
    function afterCapture(then: var): void {
        if (!root.running) {
            then();
            return;
        }
        untilCaptured.add(then);
        root.end();
    }

    // The file stands under its name
    function afterWhole(then: var): void {
        untilWhole.add(then);
        root.end();
    }

    onRunningChanged: {
        if (!root.running)
            untilCaptured.over();
        else if (SessionManager.locked)
            Quickshell.execDetached(["python3", root.script, "discard"]);
    }

    Process {
        id: finish

        command: ["python3", root.script, "finish"]
        onExited: {
            untilCaptured.over();
            untilWhole.over();
        }
    }

    Waiting {
        id: untilCaptured

        interval: 1000
    }

    Waiting {
        id: untilWhole

        interval: 20000
    }
}
