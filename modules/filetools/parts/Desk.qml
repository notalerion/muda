// SPDX-License-Identifier: GPL-3.0-or-later
// What the window was opened for, and the way to filetools.py, which does the work, also after this window is gone
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property var files: (Quickshell.env("MUDA_TOOL_FILES") ?? "").split("\n").filter(f => f).map(f => f.replace(/%0A/g, "\n").replace(/%25/g, "%"))
    readonly property bool several: root.files.length > 1
    readonly property string first: root.nameOf(root.files[0] ?? "")
    property string error: ""
    property bool handingOver: false

    function tr(text: string): string {
        return text;
    }

    function nameOf(path: string): string {
        return path.split("/").pop();
    }

    function ask(verb: string, what: var, done: var): void {
        root.hand(asker, verb, what, done);
    }

    function hand(helper: Helper, verb: string, what: var, done: var): void {
        helper.call([verb], answer => {
            root.error = answer.error ?? "";
            done?.(answer);
        }, null, JSON.stringify(Object.assign({ files: root.files }, what)) + "\n");
    }

    // Hands the work over and goes
    function work(verb: string, what: var): void {
        if (root.handingOver)
            return;
        root.handingOver = true;
        root.error = "";
        root.hand(worker, verb, what, answer => {
            root.handingOver = Boolean(answer.ok);
            if (answer.ok)
                Qt.quit();
        });
    }

    Helper {
        id: asker

        script: Qt.resolvedUrl("../filetools.py")
        python: ["python3", "-B"]
    }

    Helper {
        id: worker

        script: Qt.resolvedUrl("../filetools.py")
        python: ["python3", "-B"]
    }
}
