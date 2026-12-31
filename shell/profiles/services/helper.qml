// SPDX-License-Identifier: GPL-3.0-or-later
// Runs one of the .py files beside this one, or another program, and hands over its answer, one call after the other.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property string script
    // Another program for calls that begin with this word: { word: program }
    property var others: ({})
    // The same call twice is meant twice
    property bool repeats: false
    // Seconds a call may take, 0: as long as it wants
    property int limit: 0
    property var queue: []
    readonly property bool busy: proc.running
    property string running: ""

    // done(answer): what the program said, { ok: false, error } when it said nothing, with `unstarted` when it is not there.
    // line(answer): each line, at once. input: for its stdin, where nobody can read it on the command line
    function call(args: var, done: var, line: var, input = ""): void {
        if (!root.repeats && input === "" && root.waits(args))
            return;
        root.queue = [...root.queue, { args, done, line, input }];
        root.next();
    }

    function waits(args: var): bool {
        return root.queue.some(t => t.args.join("\n") === args.join("\n"));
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
        if (proc.running)
            return;
        if (!proc.began)
            proc.last = Object.assign({ unstarted: true }, proc.last);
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
        const program = Qt.resolvedUrl(root.others[root.running] ?? root.script).toString().replace(/^file:\/\//, "");
        proc.command = [...(program.endsWith(".py") ? ["python3"] : []), program, ...proc.task.args];
        proc.stdinEnabled = proc.task.input !== "";
        proc.began = false;
        proc.running = true;
        if (root.limit > 0)
            patience.restart();
    }

    Process {
        id: proc

        property var task: null
        property var last: ({})
        property bool began: false
        // The last line of ours in what Python says when it falls, and the kind of error
        property string fellAt: ""
        property string fellWith: ""

        onStarted: {
            proc.began = true;
            if (proc.task.input === "")
                return;
            proc.write(proc.task.input);
            proc.task.input = "";
            proc.stdinEnabled = false;
        }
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
