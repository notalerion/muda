// SPDX-License-Identifier: GPL-3.0-or-later
// Care of the computer: looks for what is wrong and repairs it, cleans by rules, keeps backups. The work is done by
// modules/care/*.py; this says it in words. Nothing runs here unless a page asks; the state of a backup comes from its files.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.modules.nexus
import qs.pieces
import qs.utils

Scope {
    id: root

    property var clock: null
    // For the sizes, and to look again after cleaning
    property var storage: null
    property var openTasks: () => {}

    readonly property string folder: `${Paths.modules}/care`
    readonly property string runtime: `${String(Quickshell.env("XDG_RUNTIME_DIR") || "")}/muda-care`
    readonly property string stateDir: `${Paths.kept}/care`
    // False when the module is not there
    property bool available: true

    // The answer to a question every page asks first
    function heard(said: var): bool {
        root.available = said.ok || said.error !== "No answer";
        return said.ok;
    }

    function set(key: string, value: var): var {
        return ["set", key, value === true ? "on" : value === false ? "off" : String(value)];
    }

    CareWords {
        id: words
    }

    // --- Something is wrong ---

    // page: the name of the settings page where the user goes on by hand
    readonly property var areas: [
        { id: "sound", icon: "volume_up", page: "sound", title: Tr.tr("Sound"), sub: Tr.tr("Nothing is heard, or the microphone does not work") },
        { id: "network", icon: "wifi", page: "network", title: Tr.tr("Network and internet"), sub: Tr.tr("Pages do not load or come slowly, Wi-Fi does not connect") },
        { id: "bluetooth", icon: "bluetooth", page: "bluetooth", title: Tr.tr("Bluetooth"), sub: Tr.tr("Headphones, mouse or phone do not connect") },
        { id: "printer", icon: "print", page: "printers", title: Tr.tr("Printer"), sub: Tr.tr("Nothing comes out") },
        { id: "screen", icon: "monitor", page: "display", title: Tr.tr("Screen"), sub: Tr.tr("A screen stays black, is dark or slow") },
        { id: "updates", icon: "update", page: "updates", title: Tr.tr("Updates"), sub: Tr.tr("They stop with an error") },
        { id: "slow", icon: "speed", page: "storage", title: Tr.tr("The computer is slow"), sub: Tr.tr("Programs, memory, disk, heat, the start") }
    ]
    property string area: ""
    readonly property var current: root.areas.find(a => a.id === root.area) ?? null
    // [{ id, state: good|bad|note, detail, fix, title, sub }]
    property var steps: []
    // "", "looking", "repairing", "measuring", "done"
    property string phase: ""
    // Sentences: what was done, what did not work
    property var did: []
    property bool again: false
    // Why it could not look to the end
    property string broke: ""
    readonly property bool busy: ["looking", "repairing", "measuring"].includes(root.phase)
    // Offered once: what is still wrong after a repair needs the user
    readonly property bool mendable: root.phase === "done" && root.repairable.length > 0 && !root.again
    readonly property var wrong: root.steps.filter(s => s.state === "bad")
    readonly property var repairable: root.wrong.filter(s => s.fix !== "")
    readonly property string verdict: {
        if (root.phase === "looking")
            return root.again ? Tr.tr("Looking whether it works now...") : Tr.tr("Looking for the cause...");
        if (root.phase === "repairing")
            return Tr.tr("Repairing...");
        if (root.phase === "measuring")
            return Tr.tr("Measuring the line...");
        if (root.phase !== "done")
            return "";
        if (root.broke !== "")
            return Tr.tr("It could not look to the end: %1").arg(root.broke);
        if (root.mendable)
            return root.repairable.length === 1 ? Tr.tr("One thing can be repaired now.") : Tr.tr("%1 things can be repaired now.").arg(root.repairable.length);
        if (root.wrong.length > 0)
            return root.again ? Tr.tr("It is still not right. What is marked needs you.") : Tr.tr("The cause was found. What is marked needs you.");
        return root.again ? Tr.tr("Repaired. Try it now.") : Tr.tr("Everything looks right here.");
    }

    function look(area: string): void {
        looker.stop();
        root.area = area;
        root.did = [];
        root.again = false;
        root.search();
    }

    function search(): void {
        const area = root.area;
        root.steps = [];
        root.broke = "";
        root.phase = "looking";
        looker.call(["look", area], said => {
            if (area !== root.area)
                return;
            root.broke = root.heard(said) ? "" : words.problem(said.error);
            root.phase = "done";
        }, said => {
            if (said.id && area === root.area)
                root.steps = [...root.steps, Object.assign({}, said, words.step(area, said))];
        });
    }

    // Everything that is safe, in the order in which it was found; then it looks again
    function repair(ids: var): void {
        const area = root.area;
        const list = ids ?? root.repairable.map(s => s.fix);
        if (list.length === 0 || root.phase !== "done")
            return;
        root.phase = "repairing";
        root.did = [];
        looker.call(["fix", area, ...list.filter((f, i) => list.indexOf(f) === i)], () => {
            if (area !== root.area)
                return;
            root.again = true;
            root.search();
        }, said => {
            if (said.did)
                root.did = [...root.did, { good: said.ok, text: words.repair(area, said, root.steps.find(s => s.fix === said.did)?.title ?? said.did) }];
        });
    }

    function press(step: var): void {
        if (step.act === "tasks")
            root.openTasks();
        else if (step.act === "measure")
            root.measure(step);
        else
            root.repair([step.fix]);
    }

    function measure(step: var): void {
        const area = root.area;
        if (root.phase !== "done")
            return;
        root.phase = "measuring";
        root.did = [];
        let answer = { ok: false, detail: "" };
        looker.call(["fix", area, step.costs ? "measure-anyway" : "measure"], () => {
            if (area !== root.area)
                return;
            root.phase = "done";
            const countsNow = Object.assign({}, step, { costs: true });
            if (answer.detail === "counts")
                root.steps = root.steps.map(s => s.id === step.id ? Object.assign(countsNow, words.step(area, countsNow)) : s);
            else
                root.did = [{ good: answer.ok, text: words.measured(answer) }];
        }, said => {
            if (said.did)
                answer = said;
        });
    }

    function leave(): void {
        if (root.phase !== "repairing") {
            looker.stop();
            root.area = "";
            root.phase = "";
        }
    }

    // The programs that start by themselves are weighed by their first half minute
    Timer {
        running: true
        interval: 35000
        onTriggered: Quickshell.execDetached(["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" boot-note; fi; exec python3 -B "$2" note', "sh", Paths.pulse, `${root.folder}/start.py`])
    }

    // --- Cleaning by itself ---

    // { on, every, thumbnails, caches, bin, downloads }: ages in days, 0 is never
    property var rules: ({})
    property var lastClean: ({})
    // What would go now: [{ id, size, count, names, title }]; null: not looked yet
    property var toClean: null
    property var packagesAlone: null
    property real logs: 0
    readonly property bool cleaning: cleaner.running === "run" || cleaner.running === "logs"
    property string cleanError: ""

    readonly property var cleanRules: [
        { key: "thumbnails", title: Tr.tr("Small previews of pictures"), sub: Tr.tr("Older than this") },
        { key: "caches", title: Tr.tr("Temporary files of programs"), sub: Tr.tr("Of programs that changed nothing there for this long. Downloaded models stay") },
        { key: "bin", title: Tr.tr("What is in the bin"), sub: Tr.tr("Gone for good after this long") },
        { key: "downloads", title: Tr.tr("Files in Downloads"), sub: Tr.tr("Not changed for this long: they go to the bin. Files that were only opened go too") }
    ]
    readonly property var ages: [{ text: Tr.tr("Never"), value: 0 }, { text: Tr.tr("After 14 days"), value: 14 }, { text: Tr.tr("After 30 days"), value: 30 }, { text: Tr.tr("After 60 days"), value: 60 }, { text: Tr.tr("After 180 days"), value: 180 }]
    readonly property var cleanTimes: [{ text: Tr.tr("Every week"), value: "week" }, { text: Tr.tr("Every month"), value: "month" }, { text: Tr.tr("When the disk is almost full"), value: "low" }]
    readonly property string cleanText: {
        const last = root.lastClean;
        if (!last.time)
            return root.rules.on ? Tr.tr("On, not needed yet") : Tr.tr("Off");
        const moved = last.moved > 0 ? ` ${Tr.tr("%1 went to the bin.").arg(root.size(last.moved))}` : "";
        return Tr.tr("Last time %1: %2 freed.").arg(root.when(last.time)).arg(root.size(last.freed)) + moved;
    }

    function size(bytes: real): string {
        return root.storage?.size(bytes) ?? "";
    }

    function loadClean(): void {
        cleaner.call(["status"], said => {
            if (!root.heard(said))
                return;
            root.rules = said.wishes;
            root.lastClean = said.last;
            root.packagesAlone = said.packagesAlone;
            root.logs = said.logs;
        }, null);
        cleaner.call(["preview"], said => {
            if (said.ok)
                root.toClean = said.items.map(i => Object.assign(i, { title: root.cleanRules.find(r => r.key === i.id)?.title ?? i.id }));
        }, null);
    }

    function cleanDo(args: var): void {
        root.cleanError = "";
        cleaner.call(args, said => {
            root.cleanError = said.ok ? (said.errors ?? []).length > 0 ? Tr.tr("Could not be removed: %1").arg(said.errors.join(", ")) : "" : words.problem(said.error);
            root.loadClean();
            if (args[0] === "run")
                root.storage?.look();
        }, null);
    }

    function setRule(key: string, value: var): void {
        // At once on the page; the file follows
        root.rules = Object.assign({}, root.rules, { [key]: value });
        root.cleanDo(root.set(key, value));
    }

    function cleanNow(): void {
        root.cleanDo(["run"]);
    }

    function cleanLogs(): void {
        root.cleanDo(["logs"]);
    }

    function setPackagesAlone(on: bool): void {
        root.cleanDo(["packages", on ? "on" : "off"]);
    }

    // --- Backup ---

    property var backup: ({})
    readonly property bool ready: root.backup.wishes !== undefined
    readonly property var plan: root.backup.wishes ?? ({})
    readonly property var target: root.plan.target ?? null
    readonly property var last: root.backup.last ?? ({})
    readonly property var tested: root.backup.test ?? ({})
    readonly property var missing: (root.last.missing ?? []).filter(f => (root.plan.folders ?? []).includes(f))
    // [{ folder, was, now }]: they lost nearly all their files. Until somebody answers no old copy is thinned
    property var doubt: []
    readonly property int readingTime: 500
    property real doubtShownAt: 0
    property string doubtTold: ""

    onDoubtTextChanged: root.doubtShownAt = Date.now()

    readonly property string doubtText: root.doubt.map(d => (d.now === 0 ? Tr.trN("%1 is empty, before it had %n file.", "%1 is empty, before it had %n files.", d.was) : Tr.trN("%1 has %n file, before it had %2.", "%1 has %n files, before it had %2.", d.now)).arg(d.folder).arg(d.was)).join(" ")
    readonly property string doubtAdvice: Tr.tr("If a disk belongs there, connect it and look again. No older copy goes until you answer.")
    readonly property string doubtAsks: root.doubt.length ? `${root.doubtText} ${root.doubtAdvice}` : ""
    // { running, part, left, files, size } while one runs, by whomever it was started
    property var progress: ({})
    readonly property bool running: Boolean(root.progress.running)
    property bool connecting: false
    property bool testing: slow.running === "test"
    property string error: ""
    // null: not asked yet
    property var copies: null

    // Days since the last copy; -1 when there is none
    readonly property int days: root.last.time ? Math.max(0, Math.floor((Date.now() / 1000 - root.last.time) / 86400)) : -1
    // "off", "running", "bad", "good", "new" (nothing copied yet)
    readonly property string level: !root.target ? "off" : root.running ? "running" : root.last.error || root.backup.late || root.tested.error || root.doubt.length || root.missing.length ? "bad" : root.last.time ? "good" : "new"
    readonly property string costText: root.backup.waits && !root.running ? Tr.tr("The next copy waits for another network, this one counts what it loads. Started by hand it goes anyway.") : ""
    readonly property string sentence: [root.stateText, root.costText].filter(Boolean).join(" ")
    readonly property string stateText: {
        if (root.ready && !root.backup.tool)
            return Tr.tr("Backups need the package restic, which is not installed.");
        switch (root.level) {
        case "off":
            return Tr.tr("There is no backup. If the disk fails, your files are gone.");
        case "running":
            return [root.progress.part > 0 ? Tr.trN("Copying: %1 %, %n file", "Copying: %1 %, %n files", root.progress.files ?? 0).arg(Math.floor(root.progress.part * 100)) : Tr.tr("Looking for what is new..."), root.doubtAsks].filter(Boolean).join(" ");
        case "bad":
            const trouble = root.last.error ? words.problem(root.last.error) : root.tested.error ? Tr.tr("The backup could not be read back: %1").arg(words.problem(root.tested.error)) : root.backup.late ? Tr.tr("There was no backup for a while.") : "";
            return [trouble, root.doubtAsks].filter(Boolean).join(" ") || Tr.tr("Not in the last copy, because it is not there: %1. Older copies are kept until it is back or off the list.").arg(root.missing.join(", "));
        case "new":
            return Tr.tr("Ready. Nothing is copied yet.");
        }
        return Tr.tr("Your files are safe: last copy %1.").arg(root.when(root.last.time));
    }
    readonly property string where: {
        const t = root.target;
        if (!t)
            return "";
        return t.kind === "disk" ? t.name || Tr.tr("Disk") : t.kind === "folder" ? t.path : t.kind === "server" ? `${t.user ? t.user + "@" : ""}${t.host}` : `${t.host}/${t.share}`;
    }
    readonly property string lastText: root.last.time ? [root.when(root.last.time), root.copyFacts(root.last), Tr.tr("%1 new").arg(root.size(root.last.added)), root.last.skipped > 0 ? Tr.tr("%1 could not be read").arg(root.last.skipped) : ""].filter(Boolean).join(" · ") : Tr.tr("Never")
    readonly property string testText: root.testing ? Tr.tr("Reading back...") : root.tested.time ? root.tested.good ? Tr.tr("%1: a part and one whole file were read back and are right").arg(root.when(root.tested.time)) : words.problem(root.tested.error) : Tr.tr("Not tried yet. It happens by itself once a month")

    readonly property var times: [{ text: Tr.tr("Every hour"), value: "hour" }, { text: Tr.tr("Every day"), value: "day" }, { text: Tr.tr("Every week"), value: "week" }]
    readonly property var keeps: [{ text: Tr.tr("One month"), value: "month" }, { text: Tr.tr("One year"), value: "year" }, { text: Tr.tr("Three years"), value: "years" }, { text: Tr.tr("Everything"), value: "all" }]
    readonly property var kinds: [
        { value: "disk", icon: "hard_drive", text: Tr.tr("Another disk"), sub: Tr.tr("A USB disk or a second one in the computer") },
        { value: "folder", icon: "folder", text: Tr.tr("Folder"), sub: Tr.tr("Any folder, also one of the network that is open") },
        { value: "share", icon: "lan", text: Tr.tr("Shared folder"), sub: Tr.tr("Of a NAS or a Windows computer (SMB)") },
        { value: "server", icon: "dns", text: Tr.tr("Server"), sub: Tr.tr("By SSH, with the key of this computer") }
    ]
    readonly property var skips: [
        { key: "games", title: Tr.tr("Games"), sub: Tr.tr("Steam, Lutris, the folder Games: they can be downloaded again") },
        { key: "machines", title: Tr.tr("Virtual machines and disk images"), sub: Tr.tr("Large, and new each time they run") },
        { key: "code", title: Tr.tr("What developer tools build"), sub: Tr.tr("node_modules, .venv and the like") },
        { key: "downloads", title: Tr.tr("Downloads"), sub: "" }
    ].map(s => Object.assign(s, { on: (root.plan.skip ?? []).includes(s.key) }))
    readonly property string passwordNote: Tr.tr("Everything is encrypted with it. Write it down on paper: without it nobody can read the copies, not even you, and a new computer asks for it.")

    function when(seconds: real): string {
        const then = new Date(seconds * 1000);
        const today = new Date();
        const days = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate()) - new Date(then.getFullYear(), then.getMonth(), then.getDate())) / 86400000);
        const time = root.clock?.time(then) ?? "";
        return days === 0 ? Tr.tr("today, %1").arg(time) : days === 1 ? Tr.tr("yesterday, %1").arg(time) : `${Qt.formatDate(then, "d MMM yyyy")}, ${time}`;
    }

    function loadBackup(): void {
        helper.call(["status"], said => {
            if (!root.heard(said))
                return;
            root.backup = said;
            root.doubt = said.doubt;
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : words.problem(said.error);
            root.loadBackup();
        }, null);
    }

    function setPlan(key: string, value: var): void {
        root.act(root.set(key, value));
    }

    function setSkip(key: string, on: bool): void {
        root.act(["skip", key, on ? "on" : "off"]);
    }

    readonly property bool wholeHome: (root.plan.folders ?? []).includes(root.backup.home)
    readonly property var kindNames: ({ documents: Tr.tr("Documents"), pictures: Tr.tr("Pictures"), music: Tr.tr("Music"), videos: Tr.tr("Videos"), downloads: Tr.tr("Downloads"), desktop: Tr.tr("Desktop") })
    // One by one, when it is not the whole home folder: [{ path, title, on }]
    readonly property var folders: {
        const known = root.backup.folders ?? {};
        const mine = root.plan.folders ?? [];
        const own = Object.keys(known).map(k => ({ path: known[k], title: root.kindNames[k] ?? k, on: mine.includes(known[k]) }));
        return [...(root.wholeHome ? [] : own), ...mine.filter(f => f !== root.backup.home && !own.some(o => o.path === f)).map(f => ({ path: f, title: f, on: true }))];
    }

    function setWhole(on: bool): void {
        root.act(["whole", on ? "on" : "off"]);
    }

    function setFolder(path: string, on: bool): void {
        root.act(["folder", on ? "add" : "remove", path]);
    }

    function addPattern(text: string): void {
        root.act(["pattern", "add", text]);
    }

    function removePattern(text: string): void {
        root.act(["pattern", "remove", text]);
    }

    function forget(): void {
        root.copies = null;
        root.act(["forget"]);
    }

    // What a form says: { kind, uuid, path, user, host, share, folder, password, twice, secret }
    function fits(form: var): bool {
        const placed = ({ disk: form.uuid, folder: form.path.startsWith("/"), server: form.host, share: form.host && form.share })[form.kind];
        return Boolean(placed) && form.password.length >= 8 && form.password === form.twice;
    }

    function isFar(kind: string): bool {
        return kind === "server" || kind === "share";
    }

    function diskText(disk: var): string {
        return disk.mount ? Tr.tr("%1 free of %2").arg(root.size(disk.free)).arg(root.size(disk.size)) : root.size(disk.size);
    }

    // Copies to that place from now on, the first at once; done() when it could be reached
    function connect(form: var, done: var): void {
        if (root.connecting || !root.fits(form))
            return;
        root.error = "";
        root.connecting = true;
        const { kind, uuid, user, host, share, password, secret } = form;
        const name = root.backup.disks?.find(d => d.uuid === uuid)?.name ?? "";
        const target = { kind, uuid, name, user, host, share, path: root.isFar(kind) ? form.folder : form.path };
        setup.call(["setup"], said => {
            root.connecting = false;
            root.error = said.ok ? "" : words.problem(said.error ?? "failed");
            root.copies = null;
            root.loadBackup();
            if (!said.ok)
                return;
            doubtFile.path = "";
            doubtFile.path = doubtFile.place;
            root.start();
            done();
        }, null, JSON.stringify({ target, password, secret }));
    }

    // It lives on without the shell
    function start(): void {
        root.error = "";
        Quickshell.execDetached(["python3", "-B", `${root.folder}/backup.py`, "run"]);
    }

    function wasMe(folders: var): void {
        root.act(["mine", ...folders]);
    }

    function wasMeAll(): void {
        if (Date.now() - root.doubtShownAt >= root.readingTime)
            root.wasMe(root.doubt.map(d => d.folder));
    }

    function askAbout(known: var): void {
        const doubt = known.doubt ?? [];
        root.doubt = doubt;
        if (doubt.length === 0)
            notices.takeBack("doubt");
        if (doubt.length === 0 || known.told || notices.lies("doubt") && root.doubtTold === root.doubtText)
            return;
        notices.takeBack("doubt");
        root.doubtTold = root.doubtText;
        const folders = doubt.map(d => d.folder);
        notices.tell(Tr.tr("A folder of the backup is nearly empty"), root.doubtAsks, "dialog-warning", {
            about: "doubt",
            buttons: [["default", Tr.tr("Open")], ["mine", Tr.tr("It was me, go on")], ["look", Tr.tr("Look again")]],
            pressed: key => key === "mine" ? root.wasMe(folders) : key === "look" ? root.start() : WindowFactory.openPage("backup")
        });
        helper.call(["told"], () => {}, null);
    }

    function stop(): void {
        root.act(["stop"]);
    }

    function test(): void {
        root.ask(["test"], () => root.loadBackup());
    }

    function ask(args: var, done: var): void {
        root.error = "";
        slow.call(args, said => {
            root.error = said.ok ? "" : words.problem(said.error);
            done(said);
        }, null);
    }

    // --- Getting files back ---

    // The file whose versions are shown: { path, folder, now, versions: [{ copy, time, size, same }] }
    property var file: null
    // What is in a copy: { copy, path, entries }
    property var shown: null
    // The folder asked for last; an answer for another one comes too late
    property string browsing: ""
    property string restored: ""
    readonly property bool searching: slow.busy

    function loadCopies(): void {
        root.ask(["list"], said => {
            if (said.ok)
                root.copies = said.copies;
        });
    }

    function versions(path: string): void {
        root.restored = "";
        root.browsing = "";
        root.file = { path, folder: false, now: null, versions: null };
        root.ask(["versions", path], said => {
            if (root.file?.path === path)
                root.file = said.ok ? said : { path, folder: false, now: null, versions: [] };
        });
    }

    function browse(copy: string, path: string): void {
        root.restored = "";
        const asked = root.browsing = `${copy} ${path}`;
        root.ask(["browse", copy, path], said => {
            if (said.ok && asked === root.browsing)
                root.shown = said;
        });
    }

    readonly property bool atTop: root.shown?.path === root.backup.home || root.shown?.path === "/"
    readonly property string shownTime: root.shown ? root.when(root.copies?.find(c => c.id === root.shown.copy)?.time ?? 0) : ""

    function openCopy(copy: var): void {
        root.browse(copy.id, copy.folders.length === 1 ? copy.folders[0] : root.backup.home);
    }

    // The folder above; from the top back to the list of copies
    function goUp(): void {
        if (root.atTop) {
            root.shown = null;
            root.browsing = "";
        } else {
            root.browse(root.shown.copy, root.shown.path.replace(/\/[^/]+$/, "") || "/");
        }
    }

    // True for a file: its versions are shown on a page of their own
    function openEntry(entry: var): bool {
        if (entry.folder)
            root.browse(root.shown.copy, entry.path);
        else
            root.versions(entry.path);
        return !entry.folder;
    }

    function copyFacts(copy: var): string {
        return Tr.trN("%n file, %1", "%n files, %1", copy.files).arg(root.size(copy.size));
    }

    function entryFacts(entry: var): string {
        return entry.folder ? "" : [entry.size < 0 ? "" : root.size(entry.size), root.when(entry.time)].filter(Boolean).join(" · ");
    }

    // how: "here" (what is there gets another name), "beside", "look"
    function restore(copy: string, path: string, how: string): void {
        root.restored = "";
        root.ask(["restore", copy, path, how], said => {
            if (!said.ok)
                return;
            if (how === "look")
                Paths.openFolder(said.path);
            else
                root.restored = said.path;
        });
    }

    // `muda care versions PATH` leaves the path here and opens the page
    function takeWanted(): void {
        wanted.reload();
        const got = Json.read(wanted.text(), null, "backup, wanted.json");
        if (!got || Date.now() / 1000 - got.time > 30 || got.time === wanted.taken)
            return;
        wanted.taken = got.time;
        root.versions(got.path);
    }

    FileView {
        id: wanted

        property real taken: 0

        path: `${root.runtime}/wanted.json`
        preload: false
        blockAllReads: true
        printErrors: false
    }

    // While a page shows the backup
    property int watchers: 0

    function hold(on: bool): void {
        root.watchers += on ? 1 : -1;
        if (on)
            root.loadBackup();
    }

    FileView {
        id: progressFile

        function take(text: string): void {
            const was = root.running;
            root.progress = Json.read(text, {}, "backup.json");
            if (was && !root.running) {
                root.copies = null;
                root.loadBackup();
            }
        }

        path: root.watchers > 0 && root.ready ? `${root.runtime}/backup.json` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: take(text())
        onLoadFailed: take("")
    }

    Notices {
        id: notices

        app: Tr.tr("Backup")
    }

    FileView {
        id: doubtFile

        readonly property string place: `${root.stateDir}/folders.json`

        path: doubtFile.place
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const said = Json.read(text(), null, "backup, folders.json");
            if (said)
                root.askAbout(said);
        }
    }

    HelperProcess {
        id: setup

        script: `file://${root.folder}/backup.py`
    }

    HelperProcess {
        id: looker

        script: `file://${root.folder}/repair.py`
    }

    HelperProcess {
        id: cleaner

        script: `file://${root.folder}/clean.py`
    }

    HelperProcess {
        id: helper

        script: `file://${root.folder}/backup.py`
    }

    // What waits for the disk or the network
    HelperProcess {
        id: slow

        script: `file://${root.folder}/backup.py`
    }
}
