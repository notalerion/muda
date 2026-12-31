// SPDX-License-Identifier: GPL-3.0-or-later
// Runs one of the .py files beside this one, or another program, and hands over its answer, one call after the other.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property string script
    // Seconds a call may take, 0: as long as it wants
    property int limit: 0
    property var queue: []
    readonly property bool busy: proc.running
    property string running: ""

    // done(answer): what the program said, { ok: false, error } when it said nothing. line(answer): each line, at once
    function call(args: var, done: var, line: var): void {
        // The same question is already waiting
        if (root.queue.some(t => t.args.join("\n") === args.join("\n")))
            return;
        root.queue = [...root.queue, { args, done, line }];
        root.next();
    }

    // Nobody hears the rest of what was running
    function stop(): void {
        root.queue = [];
        proc.task = Object.assign({}, proc.task, { done: null, line: null });
        proc.running = false;
        Qt.callLater(root.finishUnstarted);
    }

    function finish(): void {
        const task = proc.task;
        if (!task || task.ended)
            return;
        task.ended = true;
        patience.stop();
        root.running = "";
        task.done?.(proc.last);
        Qt.callLater(root.next);
    }

    // A program that cannot be started never says that it ended
    function finishUnstarted(): void {
        if (!proc.running)
            root.finish();
    }

    Timer {
        id: patience

        interval: root.limit * 1000
        onTriggered: proc.running = false
    }

    function next(): void {
        if (proc.running || proc.task?.ended === false || root.queue.length === 0)
            return;
        proc.task = Object.assign({ ended: false }, root.queue[0]);
        proc.last = { ok: false, error: "No answer" };
        proc.fellAt = "";
        proc.fellWith = "";
        root.queue = root.queue.slice(1);
        root.running = proc.task.args[0];
        const program = Qt.resolvedUrl(root.script).toString().replace(/^file:\/\//, "");
        proc.command = [...(program.endsWith(".py") ? ["python3"] : []), program, ...proc.task.args];
        proc.running = true;
        if (root.limit > 0)
            patience.restart();
    }

    Process {
        id: proc

        property var task: null
        property var last: ({})
        // The last line of ours in what Python says when it falls, and the kind of error
        property string fellAt: ""
        property string fellWith: ""

        stdout: SplitParser {
            onRead: text => {
                try {
                    proc.last = JSON.parse(text);
                    proc.task.line?.(proc.last);
                } catch (e) {
                    console.warn(`${root.script}: ${e}`);
                }
            }
        }
        stderr: SplitParser {
            onRead: text => {
                const at = /^\s+File "([^"]+\.py)", line (\d+)/.exec(text);
                if (at && !at[1].startsWith("/usr/lib/python"))
                    proc.fellAt = `${at[1]}:${at[2]}`;
                else if (/^[A-Z]\w+(:|$)/.test(text))
                    proc.fellWith = text.split(":")[0];
            }
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            if (code !== 0 && proc.fellAt !== "")
                console.warn(`${proc.fellAt}: ${proc.fellWith}`);
            root.finish();
        }
        onRunningChanged: {
            if (!running)
                Qt.callLater(root.finishUnstarted);
        }
    }
}
