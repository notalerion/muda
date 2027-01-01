// SPDX-License-Identifier: GPL-3.0-or-later
// The user's programs, best known first: pinned to the bar, then to Start; without any, the default one of each everyday kind,
// else the one opened most, else by name, so that they stay the same. `all`: then every other one, most used first
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models

QtObject {
    id: root

    required property var apps
    property bool all: false
    readonly property var list: {
        const own = [root.apps?.pinnedBar, root.apps?.favourites].filter(l => l?.length > 0).map(l => Array.from(l).map(String));
        const used = {};
        for (const a of root.apps?.entries ?? [])
            used[a.id] = a.frequency || 0;
        // A browser may be the default for mail too: the first in the list counts
        const rank = a => root.defaults.includes(a.id) ? root.defaults.indexOf(a.id) : 99;
        const every = ProgramFiles.list.filter(a => !a.noDisplay).sort((a, b) => rank(a) - rank(b) || (used[b.id] ?? 0) - (used[a.id] ?? 0) || (a.id < b.id ? -1 : 1));
        const kinds = ["WebBrowser", "FileManager", "TerminalEmulator", "TextEditor", "Calculator", "Player", "Viewer", "Email", "Game"];
        const first = own.length > 0 ? (root.all ? [].concat(...own) : own[0]) : kinds.map(k => every.find(a => a.categories.includes(k))?.id ?? "");
        return (root.all ? first.concat(every.map(a => a.id)) : first).filter((id, i, l) => id !== "" && l.indexOf(id) === i);
    }
    property list<string> defaults: []
    readonly property Process question: Process {
        running: true
        command: ["sh", "-c", "xdg-settings get default-web-browser; for t in inode/directory text/plain video/mp4 image/png x-scheme-handler/mailto; do xdg-mime query default $t; done"]

        stdout: StdioCollector {
            onStreamFinished: root.defaults = text.trim().split("\n").map(l => l.replace(/\.desktop$/, ""))
        }
    }
}
