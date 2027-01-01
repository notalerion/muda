// SPDX-License-Identifier: GPL-3.0-or-later
// Programs that were open during an update and still run in their old version. Looked at once when an update has ended
// (updates.qml), and again when a page shows them. Nothing is closed without a press.
// New: looked at openAgain.qml, which starts them again, and oldprograms.py, which finds and closes them
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n

Scope {
    id: root

    property var again: null
    property var closedWindows: null

    property var programs: []
    property var closing: ({})
    property string trouble: ""
    readonly property string names: [...new Set(root.programs.map(p => p.name))].join(", ")
    readonly property string text: root.programs.length > 0 ? Tr.tr("These programs still run in their old version: %1").arg(root.names) : ""

    function look(done = null): void {
        helper.call(["look"], said => {
            if (said.ok)
                root.programs = said.programs.map(p => Object.assign({ name: root.again.programsOf(p.windows) }, p));
            done?.();
        }, null);
    }

    function refresh(): void {
        root.trouble = "";
        if (root.programs.length > 0)
            root.look();
    }

    function isClosing(pid: int): bool {
        return root.closing[pid] !== undefined;
    }

    function buttonText(pid: int): string {
        return root.isClosing(pid) ? Tr.tr("Do not open again") : Tr.tr("Open again");
    }

    function press(program: var): void {
        root.trouble = "";
        if (root.isClosing(program.pid))
            root.leaveClosed(program.pid);
        else
            root.closeAndOpen(program);
    }

    function leaveClosed(pid: int): void {
        root.closing[pid].stop();
        root.letGo(pid);
    }

    function closeAndOpen(program: var): void {
        const closer = closerComponent.createObject(root);
        root.closing = Object.assign({}, root.closing, { [program.pid]: closer });
        closer.call(["close", String(program.pid)], said => {
            root.letGo(program.pid);
            root.closed(program, said);
        }, null);
    }

    function letGo(pid: int): void {
        const rest = Object.assign({}, root.closing);
        rest[pid]?.destroy();
        delete rest[pid];
        root.closing = rest;
    }

    function closed(program: var, said: var): void {
        if (said.gone) {
            root.programs = root.programs.filter(p => p.pid !== program.pid);
            root.closedWindows.forget(program.windows.map(w => w.group));
            root.again.open(program.windows, "", () => root.trouble = root.again.error);
        } else if (!said.ok) {
            root.trouble = Tr.tr("%1 could not be closed").arg(program.name);
        } else if (said.windows === 0) {
            root.trouble = Tr.tr("%1 still runs without a window. End it at its icon in the bar, then open it again").arg(program.name);
        } else {
            root.trouble = Tr.tr("%1 is still open").arg(program.name);
        }
    }

    HelperProcess {
        id: helper

        script: "oldprograms.py"
        repeats: true
    }

    Component {
        id: closerComponent

        HelperProcess {
            script: "oldprograms.py"
        }
    }
}
