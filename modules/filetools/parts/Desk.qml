// SPDX-License-Identifier: GPL-3.0-or-later
// What the window was opened for, and the way to filetools.py, which does the work, also after this window is gone
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var files: (Quickshell.env("MUDA_TOOL_FILES") ?? "").split("\n").filter(f => f).map(f => f.replace(/%0A/g, "\n").replace(/%25/g, "%"))
    readonly property bool several: root.files.length > 1
    readonly property string first: root.nameOf(root.files[0] ?? "")
    property string error: ""

    function tr(text: string): string {
        return text;
    }

    function nameOf(path: string): string {
        return path.split("/").pop();
    }

    function ask(verb: string, what: var, done: var): void {
        const call = caller.createObject(root, { verb, what: Object.assign({ files: root.files }, what), done });
        call.running = true;
    }

    // Hands the work over and goes
    function work(verb: string, what: var): void {
        root.error = "";
        root.ask(verb, what, answer => {
            if (answer.ok)
                Qt.quit();
        });
    }

    Component {
        id: caller

        Process {
            id: call

            property string verb
            property var what
            property var done
            property bool answered: false

            command: ["python3", "-B", Quickshell.shellPath("filetools.py"), verb]
            stdinEnabled: true
            onStarted: write(JSON.stringify(what) + "\n")
            stdout: SplitParser {
                onRead: line => {
                    call.answered = true;
                    const answer = JSON.parse(line);
                    root.error = answer.error ?? "";
                    call.done?.(answer);
                }
            }
            onExited: { // qmllint disable signal-handler-parameters
                if (!call.answered)
                    root.error = root.tr("That did not work");
                call.destroy();
            }
        }
    }
}
