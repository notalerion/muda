// SPDX-License-Identifier: GPL-3.0-or-later
// Memory or disk almost full, a disk that can only be read since a fault, and what was closed when the memory was full. plugins/muda-core/src/watch.rs sleeps until
// there is something to say. It hears the cameras too.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import Caelestia.I18n
import qs.pieces
import qs.profiles.services
import qs.utils

Scope {
    id: root

    // Drives with deleted files on them: [{ place, count, full }]
    property var bins: []

    signal cameraTurned
    signal roomWanted
    signal faultFound(place: string)
    signal worked(said: var)

    // "look" is answered with worked(): who worked since the line before
    function ask(line: string): void {
        watcher.write(`${line}\n`);
    }

    function tell(line: string): void {
        const said = Json.read(line, null, "muda-core watch");
        if (!said)
            return;
        // The names come from programs
        const name = String(said.name ?? "").replace(/[<>&"\n]/g, "");
        if (said.what === "camera") {
            root.cameraTurned();
        } else if (said.what === "work") {
            root.worked(said);
        } else if (said.what === "bins") {
            root.bins = said.drives;
        } else if (said.what === "closed") {
            // In the words of earlyoom: Notifs makes the message people understand
            notices.tell("Low memory", `process 1 "${name}"`, "", { app: "earlyoom", options: ["-u", "critical"] });
        } else if (said.what === "memory") {
            const entry = name ? ProgramFiles.heuristicLookup(name)?.name || name : "";
            const most = entry ? Tr.tr("%1 uses the most: %2 GB.").arg(entry.replace(/[<>&]/g, "")).arg((said.mb / 1024).toFixed(1)) + " " : "";
            root.warn(["-t", "30000"], Tr.tr("The memory is almost full"), most + Tr.tr("Close what you do not need, or the computer will close something by itself."), "memory", {
                buttons: [["default", Tr.tr("Open Task Manager")]],
                pressed: () => Quickshell.execDetached([`${Paths.modules}/task-manager/open`])
            });
        } else if (said.what === "disk") {
            root.warn([], Tr.tr("The disk is almost full"), Tr.tr("%1 GB are left. Updates and programs stop working when it is full: see which files take the most, or empty the recycle bin.").arg((said.mb / 1024).toFixed(1)), "drive-harddisk", {
                buttons: [["default", Tr.tr("See what fills it")]],
                pressed: () => root.roomWanted()
            });
        } else if (said.what === "readonly") {
            root.faultFound(String(said.place ?? ""));
        }
    }

    function tellFault(place: string): void {
        const disk = ["/", "/home"].includes(place) ? Tr.tr("the disk of this computer") : place.split("/").pop();
        root.warn([], Tr.tr("Nothing can be saved on %1").arg(disk), Tr.tr("The system found a fault on it and lets it only be read. Copy what you need to another disk first."), "drive-harddisk", {});
    }

    function warn(time: var, title: string, text: string, icon: string, how: var): void {
        notices.tell(title, text, icon, Object.assign({ options: ["-u", "critical", ...time] }, how));
    }

    Notices {
        id: notices

        app: "Muda"
    }

    Process {
        id: watcher

        command: [`${Paths.core}`, "watch"]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.tell(line)
        }
    }
}
