// SPDX-License-Identifier: GPL-3.0-or-later
// The things of an old disk, a stick, a folder or a file of Muda come along, and that file is saved: what the page shows and asks. The work does `muda-core movein`,
// one program for as long as somebody looks or it copies; what is said to it and back: plugins/muda-core/src/movein/mod.rs
// New: looked at near.qml (a program that is told things while it runs) and care.qml (knows only its own copies)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Scheme
import qs.modules.nexus
import qs.pieces
import qs.services
import qs.utils
import "moveIn.js" as MoveIn

Scope {
    id: root

    required property var services

    // choose, opening, password, homes, list, taking, done; save, saving, saved
    property string phase: "choose"
    property string trouble: ""

    property int visitors: 0
    property var picker: null
    readonly property bool picking: FilePick.asked !== null && FilePick.asked === root.picker
    property var disks: []
    property var source: null
    property var people: []
    property int person: -1
    property var found: []
    readonly property var kinds: file.said ? file.kinds : root.found
    property var marked: []
    property real copied: 0
    property string now: ""
    property var before: null
    property var record: null
    property var saved: ({ path: "", left: [] })

    readonly property var last: kept.values.last ?? null
    readonly property bool taking: root.phase === "taking"
    readonly property bool busy: root.taking || root.phase === "saving"
    readonly property bool canStop: root.taking && !file.said

    readonly property var chosen: root.kinds.filter(k => root.marked.includes(k.id))
    readonly property bool counting: root.chosen.some(k => !k.counted)
    readonly property real needed: root.sum("new")
    readonly property real whole: root.sum("bytes")
    readonly property real room: root.chosen.reduce((least, k) => Math.min(least, k.free), Infinity)
    readonly property bool fits: root.needed <= root.room
    readonly property bool ready: root.phase === "list" && root.chosen.length > 0 && !root.counting && root.fits
    readonly property bool allMarked: root.kinds.some(root.markedWithAll) && root.kinds.every(k => !root.markedWithAll(k) || root.marked.includes(k.id))
    readonly property real done: root.whole > 0 ? Math.min(1, root.copied / root.whole) : 0

    readonly property var folderNames: ({
            desktop: Tr.tr("Desktop"),
            documents: Tr.tr("Documents"),
            downloads: Tr.tr("Downloads"),
            music: Tr.tr("Music"),
            pictures: Tr.tr("Pictures"),
            videos: Tr.tr("Videos")
        })
    readonly property var refusals: ({
            damaged: Tr.tr("This file is damaged. Save it again on the other computer"),
            full: Tr.tr("There is no room left at that place"),
            gpg: Tr.tr("The encryption (gnupg) does not work on this computer"),
            large: Tr.tr("This is too large for one file. Smaller pictures or films as wallpaper help"),
            newer: Tr.tr("This file is from a newer Muda. Update this computer first"),
            strange: Tr.tr("This is not a file that Muda saved"),
            wifi: Tr.tr("The saved Wi-Fi was not given out, so nothing was saved"),
            write: Tr.tr("Nothing can be saved at that place. Choose another folder"),
            away: Tr.tr("This disk is not there any more"),
            bitlocker: Tr.tr("This disk is locked by BitLocker. Unlock it in Windows first"),
            broken: Tr.tr("This disk cannot be read. It may be broken"),
            nothing: Tr.tr("There is nothing on this disk that can be read"),
            permission: Tr.tr("Without the permission the disk cannot be opened"),
            running: Tr.tr("Things are being brought already, in another window or session"),
            silent: Tr.tr("This disk does not answer"),
            unclean: Tr.tr("This disk was not closed properly, and reading it would change it. Start its own system once, shut it down and try again"),
            unreadable: Tr.tr("This cannot be read"),
            windows: Tr.tr("This disk was not closed by Windows. Start Windows once and shut it down with Restart")
        })
    readonly property var ends: ({
            done: Tr.tr("Done. This is what came."),
            stopped: Tr.tr("Stopped. What came until then stays."),
            gone: Tr.tr("The disk was taken away in the middle. What came until then stays."),
            full: Tr.tr("This computer is full. What came until then stays."),
            silent: Tr.tr("The disk stopped answering. What came until then stays."),
            broken: Tr.tr("It ended before it was through. What came until then stays. Bring it again: what is here already is left out.")
        })

    readonly property string sourceName: root.source ? root.source.path ? root.shown(root.source.path.split("/").pop() || "/") : root.diskName(root.source) : ""
    readonly property string sentence: ({
            choose: root.disks.length > 0 ? Tr.tr("Choose the disk they are on, or a folder. Nothing on it is changed.") : Tr.tr("Plug in the old disk or a stick with your files, it appears here. Or choose a folder."),
            opening: Tr.tr("Looking at %1...").arg(root.sourceName),
            password: (root.source?.path ? Tr.tr("%1 is encrypted. Write the password that was chosen when it was saved.") : Tr.tr("%1 is encrypted. Its password is only used to read it.")).arg(root.sourceName),
            homes: Tr.tr("Whose things should come?"),
            list: file.said && root.kinds.length > 0 ? [Tr.tr("Mark what should come. What you have here stays."), file.leftNames.length > 0 ? Tr.tr("Not known here, so it stays out: %1").arg(file.named(file.leftNames)) : ""].filter(Boolean).join(" ") : root.kinds.length > 0 ? Tr.tr("Mark what should come. Files you have here are never replaced.") : Tr.tr("There is nothing here that can be brought."),
            taking: Tr.tr("You can use the computer meanwhile."),
            done: root.lastSentence,
            save: Tr.tr("One file with your setups and their wallpapers, pinned programs, shortcuts and the names of your programs. Take it to the other computer on a stick."),
            saving: Tr.tr("Saving..."),
            saved: [Tr.tr("Saved: %1").arg(root.shownPath(root.saved.path)), root.saved.left.length > 0 ? Tr.tr("Not in the file: %1").arg(file.named(root.saved.left)) : "", Tr.tr("On the other computer choose it in Settings, Accounts, or at the first start.")].filter(Boolean).join("\n")
        })[root.phase] ?? ""
    readonly property string roomText: root.phase !== "list" || root.kinds.length === 0 ? "" : root.chosen.length === 0 ? Tr.tr("Nothing is marked yet") : root.counting ? Tr.tr("Counting...") : (root.fits ? Tr.tr("%1 needed, %2 free") : Tr.tr("Not enough room: %1 needed, %2 free")).arg(root.size(root.needed)).arg(root.size(root.room))
    readonly property string progressText: Tr.tr("%1 of %2").arg(root.size(Math.min(root.copied, root.whole))).arg(root.size(root.whole))
    readonly property string lastSentence: root.last ? root.ends[root.last.end] ?? root.ends.broken : ""
    // [{ id, title, sub, notes: [text] }]
    readonly property var lastRows: root.last ? [...Object.keys(root.last.kinds ?? {}).map(id => root.told(id, root.last.kinds[id])), ...file.told(root.last)] : []
    readonly property var programRows: file.programRows(root.last)
    readonly property bool canTakeBack: Object.keys(root.last?.before ?? {}).length > 0

    // [{ id, title, sub, off, disk }]
    readonly property var diskRows: root.disks.map(d => ({
                id: d.id,
                title: root.diskName(d),
                sub: [d.label ? root.shown(d.drive) : "", root.size(d.size), d.state === "bitlocker" ? root.refusals.bitlocker : d.state === "locked" ? Tr.tr("Encrypted") : ""].filter(Boolean).join(" · "),
                off: d.state === "bitlocker",
                disk: d
            }))
    readonly property var personRows: root.people.map(h => ({
                id: h.id,
                title: root.shown(h.name) || root.sourceName,
                sub: h.closed ? Tr.tr("Closed: only its owner may read it") : h.system === "windows" ? "Windows" : h.system === "linux" ? "Linux" : "",
                off: h.closed
            }))
    readonly property var kindRows: root.kinds.map(k => ({
                id: k.id,
                title: k.title ?? root.kindName(k.id, k.from),
                sub: k.sub ?? root.amount(k),
                full: k.full ?? "",
                off: !root.worth(k),
                marked: root.marked.includes(k.id)
            }))

    function sum(key: string): real {
        return root.chosen.reduce((all, k) => all + k[key], 0);
    }

    function size(bytes: real): string {
        return root.services.storage.size(bytes);
    }

    function shown(name: var): string {
        const plain = MoveIn.words(name, 300);
        return plain.length > 80 ? `${plain.slice(0, 79)}…` : plain;
    }

    function shownPath(path: string): string {
        return MoveIn.words(path, 4096);
    }

    function diskName(disk: var): string {
        return root.shown(disk.label) || root.shown(disk.drive) || root.shown(disk.device);
    }

    function kindName(id: string, from: string): string {
        return root.folderNames[id] ?? (from ? Tr.tr("Wallpaper of %1").arg(from) : Tr.tr("Wallpaper"));
    }

    function worth(kind: var): bool {
        return !kind.counted || kind.files > 0;
    }

    function markedWithAll(kind: var): bool {
        return root.worth(kind) && !kind.alone;
    }

    function amount(kind: var): string {
        if (!kind.counted)
            return Tr.tr("Counting...");
        const cloud = kind.cloud > 0 ? Tr.tr("%1 are only in OneDrive and cannot come").arg(kind.cloud) : "";
        const files = kind.files > 0 ? `${Tr.trN("%n file", "%n files", kind.files)}, ${root.size(kind.bytes)}` : cloud ? "" : Tr.tr("Empty");
        return [files, cloud].filter(Boolean).join(" · ");
    }

    function told(id: string, report: var): var {
        const count = key => report[key]?.count ?? 0;
        const notes = [
            ["renamed", Tr.trN("%n has a new name, because another file here has that name: %1", "%n have a new name, because another file here has theirs: %1", count("renamed"))],
            ["failed", Tr.trN("%n could not be brought: %1", "%n could not be brought: %1", count("failed"))],
            ["closed", Tr.trN("%n is closed, only its owner may read it: %1", "%n are closed, only their owner may read them: %1", count("closed"))],
            ["cloud", Tr.trN("%n is only in OneDrive: %1", "%n are only in OneDrive: %1", count("cloud"))],
            ["links", Tr.trN("%n is a link and was left out: %1", "%n are links and were left out: %1", count("links"))],
            ["hidden", Tr.trN("%n is hidden and was left out: %1", "%n are hidden and were left out: %1", count("hidden"))],
            ["special", Tr.trN("%n is no file and was left out: %1", "%n are no files and were left out: %1", count("special"))]
        ].filter(([key]) => count(key) > 0).map(([key, words]) => {
            const names = report[key].names.slice(0, 10).map(root.shown).join(", ");
            return words.replace("%1", () => count(key) > 10 ? `${names}, …` : names);
        });
        const came = report.files > 0 ? Tr.trN("%n file came, %1", "%n files came, %1", report.files).arg(root.size(report.bytes)) : Tr.tr("No new files");
        const there = report.there > 0 ? Tr.trN("%n was here already", "%n were here already", report.there) : "";
        return { id, title: root.kindName(id, ""), sub: [came, there].filter(Boolean).join(" · "), notes };
    }

    function enter(): void {
        root.visitors += 1;
        if (root.visitors === 1 && !root.busy)
            root.lookForDisks();
    }

    function leave(): void {
        root.visitors -= 1;
        Qt.callLater(root.rest);
    }

    // Closing its input ends it, and with it every disk is closed
    function rest(): void {
        if (root.visitors > 0 || root.busy)
            return;
        root.forget();
        helper.waiting = [];
        helper.stdinEnabled = false;
    }

    function pick(what: var): void {
        root.picker = what;
        FilePick.asked = what;
    }

    function forget(): void {
        if (root.picking)
            FilePick.asked = null;
        root.phase = "choose";
        root.trouble = "";
        root.source = null;
        root.people = [];
        root.person = -1;
        root.found = [];
        root.marked = [];
        root.record = null;
        file.said = null;
    }

    function lookForDisks(): void {
        helper.tell({ do: "sources" });
    }

    function back(): void {
        if (root.busy)
            return;
        root.forget();
        helper.close();
        root.lookForDisks();
    }

    function chooseDisk(disk: var): void {
        if (disk.state === "bitlocker" || root.phase !== "choose")
            return;
        root.source = disk;
        root.trouble = "";
        if (disk.state === "locked")
            root.phase = "password";
        else
            root.open("");
    }

    function chooseFolder(): void {
        root.pick({
            title: Tr.tr("Choose the folder with your things, or a file of Muda"),
            patterns: ["*.muda"],
            kinds: FileSystemModel.Files | FileSystemModel.Dirs,
            done: path => {
                if (root.visitors === 0 || root.phase !== "choose")
                    return;
                root.source = { path };
                root.trouble = "";
                root.open("");
            }
        });
    }

    function startSaving(): void {
        if (root.phase !== "choose")
            return;
        root.trouble = "";
        root.phase = "save";
    }

    function save(password: string): void {
        root.pick({
            title: Tr.tr("Choose the folder or stick for the file"),
            patterns: [],
            kinds: FileSystemModel.Dirs,
            done: folder => {
                if (root.visitors === 0 || root.phase !== "save")
                    return;
                const { words, pictures } = file.toSave();
                root.trouble = "";
                root.phase = "saving";
                helper.tell({ do: "save", to: `${folder}/${words.name}.muda`, words, pictures, wifi: password !== "", password, helper: NetworkSignIn.helper });
            }
        });
    }

    function openProgram(id: string): void {
        file.openProgram(id);
    }

    function open(password: string): void {
        root.phase = "opening";
        root.trouble = "";
        helper.close();
        helper.tell(Object.assign({ do: "open", password }, root.source.path ? { path: root.source.path } : { device: root.source.id }));
    }

    function choosePerson(id: int): void {
        if (!root.people.some(h => h.id === id && !h.closed))
            return;
        root.person = id;
        root.found = [];
        root.marked = [];
        root.phase = "opening";
        helper.tell({ do: "look", home: id });
    }

    function mark(id: string, on: bool): void {
        const others = root.marked.filter(k => k !== id);
        root.marked = on ? [...others, id] : others;
    }

    function markAll(on: bool): void {
        root.marked = on ? [...root.marked.filter(id => !root.kinds.some(k => k.id === id && root.markedWithAll(k))), ...root.kinds.filter(root.markedWithAll).map(k => k.id)] : [];
    }

    function bring(): void {
        if (!root.ready)
            return;
        root.before = root.chosen.some(k => k.id.startsWith("wallpaper:")) ? root.wallpaperNow() : null;
        root.copied = 0;
        root.now = "";
        root.phase = "taking";
        if (file.said) {
            if (root.marked.includes("setups"))
                helper.tell({ do: "pictures" });
            else
                root.hear({ event: "pictures", paths: {}, left: [] });
            return;
        }
        helper.tell({ do: "take", home: root.person, kinds: root.chosen.map(k => k.id) });
    }

    function bringFile(paths: var, leftPictures: var): void {
        const marked = root.chosen.map(k => k.id);
        root.record = { left: [...leftPictures], before: {} };
        file.bring(root.record, marked, paths);
        kept.change({ last: root.recordWith({ end: "broken" }) });
        const nets = marked.filter(id => id.startsWith("wifi:")).map(id => Number(id.slice(5)));
        if (nets.length > 0)
            helper.tell({ do: "wifi", use: nets, helper: NetworkSignIn.helper });
        else
            root.finish({ end: "done" });
    }

    function recordWith(said: var): var {
        return Object.assign({ kinds: {}, before: {} }, root.record, said);
    }

    function stop(): void {
        helper.tell({ do: "stop" });
    }

    function wallpaperNow(): var {
        const own = Quickshell.screens.map(s => s.name).filter(name => Wallpapers.hasScreenWallpaper(name));
        return { all: root.services.setups.ownPicture(Wallpapers.current), screens: own.map(name => ({ name, path: root.services.setups.ownPicture(Wallpapers.wallpaperForScreen(name)) })) };
    }

    function wearsWhatCame(was: var): bool {
        return was.now === undefined || was.now === Wallpapers.current && !Quickshell.screens.some(s => Wallpapers.hasScreenWallpaper(s.name));
    }

    function takeBack(): void {
        const before = root.last?.before;
        if (!before)
            return;
        if (before.wallpaper && root.wearsWhatCame(before.wallpaper)) {
            root.services.wallpaper.wearEverywhere(before.wallpaper.all || Wallpapers.stylePicture());
            for (const screen of before.wallpaper.screens)
                Wallpapers.setWallpaperForScreen(screen.name, screen.path || Wallpapers.stylePicture(), true);
        }
        file.takeBack(before);
        kept.change({ last: Object.assign({}, root.last, { before: {} }) });
    }

    function finishDisk(said: var): void {
        const worn = said.wallpaper !== "";
        if (worn)
            root.services.wallpaper.wearEverywhere(said.wallpaper);
        root.finish({ end: said.end, kinds: said.kinds, before: worn ? { wallpaper: Object.assign({ now: Wallpapers.current }, root.before) } : {} });
    }

    function finish(said: var): void {
        const ofFile = file.said !== null;
        kept.change({ last: root.recordWith(said) });
        root.phase = "done";
        root.record = null;
        file.said = null;
        if (ofFile && helper.began)
            helper.close();
        root.tellAway(Tr.tr("Your things from the other computer"), root.lastSentence, Tr.tr("See what came"));
    }

    function tellAway(title: string, text: string, button: string): void {
        if (root.visitors > 0)
            return;
        notices.tell(title, text, "folder-download", {
            buttons: [["default", button]],
            pressed: () => WindowFactory.openPage("move-in")
        });
        root.rest();
    }

    function saveEnded(trouble: string): void {
        root.trouble = trouble;
        root.phase = trouble === "" ? "saved" : "save";
        root.tellAway(Tr.tr("The file for your other computer"), trouble || root.shownPath(root.saved.path), Tr.tr("Open"));
    }

    function refuse(why: string): void {
        root.trouble = why === "wrong" ? Tr.tr("This password is wrong") : why === "locked" ? "" : root.refusals[why] ?? Tr.tr("This cannot be opened");
        root.phase = why === "wrong" || why === "locked" ? "password" : "choose";
        if (root.phase === "choose")
            root.lookForDisks();
    }

    function homes(list: var): void {
        root.people = list;
        if (list.length === 0) {
            root.trouble = Tr.tr("There are no folders of a person on it");
            root.phase = "choose";
            helper.close();
        } else if (list.length === 1 && !list[0].closed) {
            root.choosePerson(list[0].id);
        } else {
            root.phase = "homes";
        }
    }

    function hear(said: var): void {
        try {
            root.heard(said);
        } catch (e) {
            console.warn(`move in: ${e}`);
            if (root.taking)
                root.finish({ end: "broken" });
        }
    }

    function keepDisks(list: var): void {
        root.disks = list;
        const asked = root.phase === "password" ? root.source : null;
        if (asked?.id && !list.some(d => ["id", "drive", "label", "fs", "size", "state"].every(part => d[part] === asked[part])))
            root.forget();
    }

    function heard(said: var): void {
        if (said.event === "closed")
            helper.unansweredCloses = Math.max(0, helper.unansweredCloses - 1);
        else if (said.event === "sources")
            root.keepDisks(said.list);
        else if (helper.unansweredCloses > 0)
            return;
        else if (said.event === "taken" && root.canStop)
            root.finishDisk(said);
        else if (said.event === "taken" && root.taking)
            root.finish({ end: said.end });
        else if (said.event === "pictures" && root.taking)
            root.bringFile(said.paths, said.left);
        else if (said.event === "wifi" && root.taking)
            root.finish({ end: "done", wifi: said.results, wifiFailed: Boolean(said.why) });
        else if (said.event === "saved" && root.phase === "saving") {
            root.saved = said;
            root.saveEnded("");
        } else if (said.event === "refused" && root.phase === "saving")
            root.saveEnded(root.refusals[said.why] ?? Tr.tr("It could not be saved"));
        else if (said.event === "file" && root.phase === "opening") {
            root.marked = [];
            file.open(said);
            root.phase = "list";
        }
        else if (said.event === "taken" && root.phase !== "choose")
            root.refuse("silent");
        else if (said.event === "progress" && root.taking) {
            root.copied = said.bytes;
            root.now = root.shown(said.now);
        } else if (said.event === "refused" && root.taking)
            root.finish({ end: "broken" });
        else if (said.event === "refused")
            root.refuse(said.why);
        else if (said.event === "homes" && root.phase === "opening")
            root.homes(said.homes);
        else if (said.event === "kinds" && ["opening", "list"].includes(root.phase)) {
            root.found = said.list;
            root.marked = root.marked.filter(id => said.list.some(k => k.id === id && root.worth(k)));
            root.phase = "list";
        }
    }

    function ended(): void {
        if (helper.running)
            return;
        helper.unansweredCloses = 0;
        helper.began = false;
        if (root.taking)
            root.finish({ end: "broken" });
        else if (root.phase === "saving")
            root.saveEnded(Tr.tr("It could not be saved"));
        else if (["opening", "homes", "list"].includes(root.phase)) {
            root.forget();
            root.trouble = Tr.tr("The disk could not be read to the end. Try it again");
        } else if (helper.waiting.length > 0 && helper.stdinEnabled)
            root.trouble = Tr.tr("The part of Muda that reads other disks did not start");
        if (helper.waiting.length > 0 && !helper.stdinEnabled)
            helper.begin();
        else
            helper.waiting = [];
    }

    Connections {
        target: root.services.devices
        enabled: root.visitors > 0 && ["choose", "password"].includes(root.phase)

        function onDrivesChanged(): void {
            root.lookForDisks();
        }
    }

    Process {
        id: helper

        property bool began: false
        property var waiting: []
        property int unansweredCloses: 0

        function begin(): void {
            helper.stdinEnabled = true;
            helper.running = true;
        }

        function tell(wish: var): void {
            if (helper.began && helper.stdinEnabled) {
                helper.write(`${JSON.stringify(wish)}\n`);
                return;
            }
            helper.waiting = [...helper.waiting, wish];
            if (!helper.running)
                helper.begin();
        }

        function close(): void {
            helper.unansweredCloses += 1;
            helper.tell({ do: "close" });
        }

        command: [Paths.core, "movein"]
        onStarted: {
            helper.began = true;
            const wishes = helper.waiting;
            helper.waiting = [];
            wishes.forEach(helper.tell);
        }
        onRunningChanged: {
            if (!helper.running)
                Qt.callLater(root.ended);
        }
        stdout: SplitParser {
            onRead: line => {
                const said = Json.read(line, null, "move in");
                if (said)
                    root.hear(said);
            }
        }
    }

    MoveInFile {
        id: file

        services: root.services
        withSetups: root.marked.includes("setups")
    }

    Notices {
        id: notices

        app: Tr.tr("Settings")
    }

    Kept {
        id: kept

        name: "move-in"
    }
}
