// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at storage.qml, the same way of asking a helper
// The settings and data of a program: begin anew, bring back, and the question after uninstalling (programdata.py).
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.pieces

Scope {
    id: root

    property string entry: ""
    // { why, shared, size, folders, aside: [{ key, at, goes, size }] }, null while it looks
    property var seen: null
    property string error: ""
    readonly property bool busy: changer.busy
    readonly property bool can: root.seen !== null && root.seen.why === "" && !root.busy

    readonly property var words: ({
            unsure: Tr.tr("Where this program keeps its settings is not known for sure, so it cannot begin anew here."),
            shared: Tr.tr("Other programs keep theirs in the same folder, so it cannot begin anew here: %1").arg((root.seen?.shared ?? []).join(", ")),
            link: Tr.tr("Its folder is a link to another place, so it cannot begin anew here."),
            elsewhere: Tr.tr("Its folder lies on another disk or in the network, so it cannot begin anew here."),
            none: Tr.tr("It has saved nothing yet."),
            open: Tr.tr("It is still open, so nothing was changed. Save your work, close it and try again. If it does not answer, end it in the task manager."),
            held: Tr.tr("Another program is using its folder, so nothing was changed. Close that one and try again."),
            installed: Tr.tr("It is installed again, so its data stays."),
            gone: Tr.tr("What was put aside is not there any more.")
        })
    readonly property string about: {
        if (root.busy)
            return Tr.tr("Closing the program...");
        if (root.seen === null)
            return Tr.tr("Looking...");
        return root.seen.why !== "" ? root.explain(root.seen.why) : Size.words(root.seen.size);
    }
    readonly property string question: Tr.tr("Its settings, signed-in accounts, saved passwords and all else in its own folder are put aside, for a game also what was played. Files in Documents and your other folders stay. The program is closed first. For 30 days it can be brought back here, then it goes into the Recycle Bin.")
    readonly property string warning: Tr.tr("What the program has saved since then is put aside in its place.")
    readonly property var aside: (root.seen?.aside ?? []).map(a => ({
                key: a.key,
                title: Tr.tr("Put aside on %1").arg(root.moment(a.at)),
                text: Tr.tr("%1, goes into the Recycle Bin on %2").arg(Size.words(a.size)).arg(root.day(a.goes))
            }))

    function explain(word: string): string {
        return root.words[word] ?? Tr.tr("That did not work: %1").arg(word);
    }

    function day(seconds: real): string {
        return new Date(seconds * 1000).toLocaleDateString(Tr.locale, Locale.ShortFormat);
    }

    function moment(seconds: real): string {
        return new Date(seconds * 1000).toLocaleString(Tr.locale, Locale.ShortFormat);
    }

    function look(entry: string): void {
        root.entry = entry;
        root.seen = null;
        root.error = "";
        root.read();
    }

    function read(): void {
        const entry = root.entry;
        if (entry === "")
            return;
        reader.call(["look", entry], said => {
            if (entry !== root.entry)
                return;
            root.seen = said.ok ? said : { why: said.error, shared: [], size: 0, folders: [], aside: [] };
        });
    }

    function begin(name: string): void {
        if (root.can)
            root.change(["begin", root.entry, name]);
    }

    function bringBack(key: string): void {
        if (!root.busy)
            root.change(["back", root.entry, key]);
    }

    function change(args: var): void {
        const entry = root.entry;
        root.error = "";
        changer.call(args, said => {
            if (entry === root.entry)
                root.error = said.ok ? "" : root.explain(said.error);
            root.read();
            old.restart();
        });
    }

    function tellLeft(kind: string, key: string, name: string): void {
        reader.call(["left", kind, key], said => {
            const about = `${kind}:${key}`;
            notices.takeBack(about);
            if (!said.ok || said.size <= 0)
                return;
            notices.tell(Tr.tr("%1 is uninstalled").arg(name), Tr.tr("Its data is still here (%1), also accounts and passwords it saved. Installed again, the program goes on with it.").arg(Size.words(said.size)), "user-trash", {
                about: about,
                buttons: [["keep", Tr.tr("Keep")], ["bin", Tr.tr("Into the Recycle Bin")]],
                pressed: pressed => {
                    if (pressed === "bin")
                        root.throwAway(kind, key, name, said.mark);
                }
            });
        });
    }

    function throwAway(kind: string, key: string, name: string, mark: string): void {
        changer.call(["bin", kind, key, mark], said => {
            if (said.error === "changed")
                root.tellLeft(kind, key, name);
            else if (!said.ok)
                notices.tell(Tr.tr("The data of %1 is still here").arg(name), root.explain(said.error), "dialog-warning");
        });
    }

    HelperProcess {
        id: reader

        script: "programdata.py"
    }

    HelperProcess {
        id: changer

        script: "programdata.py"
    }

    Notices {
        id: notices

        app: Tr.tr("Settings")
    }

    readonly property string tidyScript: Qt.resolvedUrl("programdata.py").toString().replace(/^file:\/\//, "")

    HelperProcess {
        id: tidier

        script: "sh"
    }

    Timer {
        id: old

        interval: 60000
        running: true
        onTriggered: tidier.call(["-c", 'aside="${XDG_DATA_HOME:-$HOME/.local/share}/muda/put-aside"; if [ ! -d "$aside" ] || [ -z "$(ls -A "$aside" 2>/dev/null)" ]; then printf "{\"ok\":true,\"kept\":0}\\n"; exit 0; fi; exec python3 "$1" tidy', "sh", root.tidyScript], said => {
            old.interval = 6 * 3600 * 1000;
            if (said.kept > 0 || !said.ok)
                old.restart();
        }, null)
    }

    IpcHandler {
        target: "programData"

        function left(kind: string, key: string, name: string): void {
            root.tellLeft(kind, key, name.replace(/^name:/, ""));
        }
    }
}
