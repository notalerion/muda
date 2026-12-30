// SPDX-License-Identifier: GPL-3.0-or-later
// Memory or disk almost full, and what was closed when the memory was full. plugins/muda-core/src/watch.rs sleeps until
// there is something to say.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Scope {
    id: root

    readonly property string modules: String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")

    function tell(line: string): void {
        let said;
        try {
            said = JSON.parse(line);
        } catch (e) {
            return;
        }
        // The names come from programs
        const name = String(said.name ?? "").replace(/[<>&"\n]/g, "");
        if (said.what === "closed") {
            // In the words of earlyoom: Notifs makes the message people understand
            Quickshell.execDetached(["notify-send", "-a", "earlyoom", "-u", "critical", "--", "Low memory", `process 1 "${name}"`]);
        } else if (said.what === "memory") {
            const entry = name ? DesktopEntries.heuristicLookup(name)?.name || name : "";
            const most = entry ? Tr.tr("%1 uses the most: %2 GB.").arg(entry.replace(/[<>&]/g, "")).arg((said.mb / 1024).toFixed(1)) + " " : "";
            notice.show(["task-manager/open"], Tr.tr("Open Task Manager"), "memory", Tr.tr("The memory is almost full"), most + Tr.tr("Close what you do not need, or the computer will close something by itself."));
        } else if (said.what === "disk") {
            notice.show([], "", "drive-harddisk", Tr.tr("The disk is almost full"), Tr.tr("%1 GB are left. Updates and programs stop working when it is full: empty the recycle bin or remove programs you do not use.").arg((said.mb / 1024).toFixed(1)));
        }
    }

    Process {
        id: watcher

        command: [`${root.modules}/../build/plugins/muda-core`, "watch"]
        running: true
        stdout: SplitParser {
            onRead: line => root.tell(line)
        }
    }

    Process {
        id: notice

        property var opens: []

        function show(opens: var, button: string, icon: string, title: string, text: string): void {
            notice.running = false;
            notice.opens = opens;
            notice.command = ["notify-send", "-a", "Muda", "-i", icon, "-u", "critical", "-t", "30000", ...(button ? ["-A", `default=${button}`] : []), "--", title, text];
            notice.running = true;
        }

        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            if (answer.text.trim() === "default" && notice.opens.length > 0)
                Quickshell.execDetached([`${root.modules}/${notice.opens[0]}`]);
        }
    }
}
