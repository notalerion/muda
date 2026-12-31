// SPDX-License-Identifier: GPL-3.0-or-later
// Memory or disk almost full, and what was closed when the memory was full. plugins/muda-core/src/watch.rs sleeps until
// there is something to say.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.profiles.services
import qs.utils

Scope {
    id: root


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
            notices.tell("Low memory", `process 1 "${name}"`, "", { app: "earlyoom", options: ["-u", "critical"] });
        } else if (said.what === "memory") {
            const entry = name ? DesktopEntries.heuristicLookup(name)?.name || name : "";
            const most = entry ? Tr.tr("%1 uses the most: %2 GB.").arg(entry.replace(/[<>&]/g, "")).arg((said.mb / 1024).toFixed(1)) + " " : "";
            root.warn(Tr.tr("The memory is almost full"), most + Tr.tr("Close what you do not need, or the computer will close something by itself."), "memory", {
                buttons: [["default", Tr.tr("Open Task Manager")]],
                pressed: () => Quickshell.execDetached([`${Paths.modules}/task-manager/open`])
            });
        } else if (said.what === "disk") {
            root.warn(Tr.tr("The disk is almost full"), Tr.tr("%1 GB are left. Updates and programs stop working when it is full: empty the recycle bin or remove programs you do not use.").arg((said.mb / 1024).toFixed(1)), "drive-harddisk", {});
        }
    }

    function warn(title: string, text: string, icon: string, how: var): void {
        notices.tell(title, text, icon, Object.assign({ options: ["-u", "critical", "-t", "30000"] }, how));
    }

    Notices {
        id: notices

        app: "Muda"
    }

    Process {
        id: watcher

        command: [`${Paths.core}`, "watch"]
        running: true
        stdout: SplitParser {
            onRead: line => root.tell(line)
        }
    }
}
