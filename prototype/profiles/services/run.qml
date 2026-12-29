// SPDX-License-Identifier: GPL-3.0-or-later
// The Run box: opens an address, a file, a folder or a command as the user (run.py).
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // Newest first
    property var history: []
    property bool canBrowse: false
    // How the shell starts a program of the user: Services.qml may say it better
    property var launcher: command => Quickshell.execDetached(command)
    property string action: ""
    readonly property bool busy: proc.running

    // ok false: there is no such thing
    signal opened(ok: bool, text: string)
    signal chosen(path: string)

    function refresh(): void {
        root.start("history", "");
    }

    function open(text: string): void {
        root.start("open", text);
    }

    function remember(text: string): void {
        root.start("remember", text);
    }

    function browse(): void {
        root.start("browse", "");
    }

    function start(action: string, text: string): void {
        if (proc.running)
            return;
        root.action = action;
        proc.text = text;
        proc.command = ["python3", Qt.resolvedUrl("run.py").toString().replace(/^file:\/\//, ""), action, text];
        proc.running = true;
    }

    readonly property Process helper: Process {
        id: proc

        property string text: ""

        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            let said = { ok: false };
            try {
                said = JSON.parse(answer.text);
            } catch (e) {}
            if (root.action === "open") {
                if (said.ok)
                    root.launcher(said.command);
                root.opened(said.ok, proc.text);
            } else if (root.action === "browse") {
                if (said.ok)
                    root.chosen(said.path);
            } else if (said.ok) {
                root.history = said.history;
                root.canBrowse = said.browse;
            }
        }
    }
}
