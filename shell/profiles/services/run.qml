// SPDX-License-Identifier: GPL-3.0-or-later
// The Run box: opens an address, a file, a folder or a command as the user (run.py).
import QtQuick
import Quickshell
import qs.utils

QtObject {
    id: root

    // Newest first
    property var history: []
    property bool canBrowse: false
    readonly property bool busy: helper.busy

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
        if (helper.busy)
            return;
        helper.call([action, text], said => {
            if (action === "open") {
                if (said.ok)
                    AppRun.start(said.command, Quickshell.env("HOME"));
                root.opened(said.ok, text);
            } else if (action === "browse") {
                if (said.ok)
                    root.chosen(said.path);
            } else if (said.ok) {
                root.history = said.history;
                root.canBrowse = said.browse;
            }
        }, null);
    }

    readonly property HelperProcess helper: HelperProcess {
        script: "run.py"
    }
}
