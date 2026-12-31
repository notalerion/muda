// SPDX-License-Identifier: GPL-3.0-or-later
// Care of the computer: looks for what is wrong and repairs it, cleans by rules, keeps backups. The work is done by
// modules/care/*.py; this says it in words. Nothing runs here unless a page asks; the state of a backup comes from its files.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Scope {
    id: root

    // Time of day and date in the user's own way
    property var date: moment => Qt.formatDateTime(moment, "d MMM yyyy, hh:mm")
    // For the sizes, and to look again after cleaning
    property var storage: null

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/care`
    readonly property string runtime: `${String(Quickshell.env("XDG_RUNTIME_DIR") || "")}/muda-care`
    readonly property string stateDir: `${String(Quickshell.env("XDG_STATE_HOME") || "") || `${Quickshell.env("HOME")}/.local/state`}/muda/care`
    // False when the module is not there
    property bool available: true

    // --- Something is wrong ---

    // page: the name of the settings page where the user goes on by hand
    readonly property var areas: [
        { id: "sound", icon: "volume_up", page: "sound", title: Tr.tr("Sound"), sub: Tr.tr("Nothing is heard, or the microphone does not work") },
        { id: "network", icon: "wifi", page: "network", title: Tr.tr("Network and internet"), sub: Tr.tr("Pages do not load, Wi-Fi does not connect") },
        { id: "bluetooth", icon: "bluetooth", page: "bluetooth", title: Tr.tr("Bluetooth"), sub: Tr.tr("Headphones, mouse or phone do not connect") },
        { id: "printer", icon: "print", page: "printers", title: Tr.tr("Printer"), sub: Tr.tr("Nothing comes out") },
        { id: "screen", icon: "monitor", page: "display", title: Tr.tr("Screen"), sub: Tr.tr("A screen stays black, is dark or slow") },
        { id: "updates", icon: "update", page: "updates", title: Tr.tr("Updates"), sub: Tr.tr("They stop with an error") },
        { id: "slow", icon: "speed", page: "storage", title: Tr.tr("The computer is slow"), sub: Tr.tr("Programs, memory, disk, heat") }
    ]
    property string area: ""
    readonly property var current: root.areas.find(a => a.id === root.area) ?? null
    // [{ id, state: good|bad|note, detail, fix, title, sub }]
    property var steps: []
    // "", "looking", "repairing", "done"
    property string phase: ""
    // Sentences: what was done, what did not work
    property var did: []
    property bool again: false
    readonly property var wrong: root.steps.filter(s => s.state === "bad")
    readonly property var repairable: root.wrong.filter(s => s.fix !== "")
    readonly property string verdict: {
        if (root.phase === "looking")
            return root.again ? Tr.tr("Looking whether it works now...") : Tr.tr("Looking for the cause...");
        if (root.phase === "repairing")
            return Tr.tr("Repairing...");
        if (root.phase !== "done")
            return "";
        if (root.repairable.length > 0 && !root.again)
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
        root.phase = "looking";
        looker.call(["look", area], said => {
            if (area !== root.area)
                return;
            root.available = said.ok || said.error !== "No answer";
            root.phase = "done";
        }, said => {
            if (said.id && area === root.area)
                root.steps = [...root.steps, Object.assign({}, said, root.stepText(area, said))];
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
                root.did = [...root.did, { good: said.ok, text: root.didText(area, said) }];
        });
    }

    function leave(): void {
        if (root.phase !== "repairing") {
            looker.stop();
            root.area = "";
            root.phase = "";
        }
    }

    function stepText(area: string, s: var): var {
        const d = s.detail;
        const good = s.state === "good";
        const t = (title, fine, bad) => ({ title, sub: good ? fine : bad });
        if (s.id === "tool")
            return t(Tr.tr("The program for it"), "", Tr.tr("Needs the package %1, which is not installed").arg(d));
        const words = ({
                sound: {
                    card: () => t(Tr.tr("Sound card"), Tr.tr("Found"), Tr.tr("The system sees none. Often the package sof-firmware is missing, or it is switched off in the BIOS")),
                    server: () => t(Tr.tr("Sound service"), Tr.tr("Runs"), Tr.tr("Does not run: %1").arg(d)),
                    output: () => t(Tr.tr("Speakers or headphones"), Tr.tr("Found"), Tr.tr("No device to play on. Check the cable, or the profile of the card in Sound")),
                    plugged: () => t(Tr.tr("Chosen output"), d, d ? Tr.tr("Nothing is plugged into it. %1 is there").arg(d) : Tr.tr("Nothing is plugged into it")),
                    muted: () => t(Tr.tr("Mute"), Tr.tr("Off"), Tr.tr("%1 is muted").arg(d)),
                    quiet: () => t(Tr.tr("Volume"), d, Tr.tr("Almost zero: %1").arg(d)),
                    programs: () => t(Tr.tr("Volume of each program"), Tr.tr("None is muted"), Tr.tr("Muted: %1").arg(d)),
                    microphone: () => t(Tr.tr("Microphone"), d, Tr.tr("%1 is muted").arg(d))
                },
                network: {
                    service: () => t(Tr.tr("Network service"), Tr.tr("Runs"), Tr.tr("NetworkManager does not run")),
                    card: () => t(Tr.tr("Network card"), Tr.tr("Found"), Tr.tr("The system sees none. Its driver or firmware may be missing")),
                    switched: () => t(Tr.tr("Network"), Tr.tr("On"), Tr.tr("Switched off as a whole")),
                    "switch": () => t(Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Wi-Fi is off by a switch or a key of the computer")),
                    wifi: () => t(Tr.tr("Wi-Fi"), Tr.tr("On"), Tr.tr("Switched off")),
                    connected: () => t(Tr.tr("Connection"), d, Tr.tr("Not connected. If it does not come back, choose the network and check its password")),
                    address: () => t(Tr.tr("Address"), Tr.tr("Got one from the router"), Tr.tr("The router gave no address")),
                    portal: () => t(Tr.tr("Sign-in page"), "", Tr.tr("This network wants you to sign in: open any page in the browser")),
                    router: () => t(Tr.tr("Router"), Tr.tr("Answers"), Tr.tr("%1 does not answer. Switch it off and on").arg(d)),
                    internet: () => t(Tr.tr("Internet"), Tr.tr("Works"), Tr.tr("The network works up to the router, not beyond. Look at the router or ask your provider")),
                    names: () => t(Tr.tr("Names of pages (DNS)"), Tr.tr("Are found"), Tr.tr("Are not found, so pages do not open")),
                    clock: () => t(Tr.tr("Clock"), Tr.tr("Right"), Tr.tr("Does not set itself. With a wrong time secure pages fail"))
                },
                bluetooth: {
                    card: () => t(Tr.tr("Bluetooth adapter"), Tr.tr("Found"), Tr.tr("The system sees none")),
                    "switch": () => t(Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Bluetooth is off by a switch or a key of the computer")),
                    service: () => t(Tr.tr("Bluetooth service"), Tr.tr("Runs"), Tr.tr("Does not run")),
                    power: () => t(Tr.tr("Bluetooth"), Tr.tr("On"), Tr.tr("Switched off")),
                    paired: () => t(Tr.tr("Known devices"), Tr.tr("Found"), Tr.tr("None yet. Put the device in pairing mode and add it")),
                    connected: () => t(Tr.tr("Connection"), d, Tr.tr("Not connected: %1. Switch the device on and keep it near").arg(d))
                },
                printer: {
                    service: () => t(Tr.tr("Print service"), Tr.tr("Runs"), Tr.tr("Does not run")),
                    printer: () => t(Tr.tr("Printer"), Tr.tr("Set up"), Tr.tr("None is set up. Add it first")),
                    paused: () => t(Tr.tr("Paused"), Tr.tr("No"), Tr.tr("The system stopped it after an error: %1").arg(d)),
                    refuses: () => t(Tr.tr("New documents"), Tr.tr("Are taken"), Tr.tr("Are refused: %1").arg(d)),
                    away: () => t(Tr.tr("Switched on and reachable"), Tr.tr("Yes"), Tr.tr("%1 does not answer. Look at power, paper and cable or Wi-Fi").arg(d)),
                    jobs: () => t(Tr.tr("Waiting documents"), Tr.tr("None"), Tr.tr("%1 wait. If the first is stuck, remove it from the queue").arg(d))
                },
                screen: {
                    unused: () => t(Tr.tr("Connected screens"), Tr.tr("All in use"), Tr.tr("Plugged in but not used: %1. Switch it on in Display").arg(d)),
                    rate: () => t(Tr.tr("Refresh rate"), Tr.tr("The best it can"), Tr.tr("It can be smoother: %1").arg(d)),
                    dark: () => t(Tr.tr("Brightness"), Tr.tr("Fine"), Tr.tr("Almost zero")),
                    driver: () => t(Tr.tr("Driver of the graphics chip"), d, Tr.tr("None: the processor draws everything, which is slow"))
                },
                updates: {
                    lock: () => t(Tr.tr("Lock"), Tr.tr("Free"), Tr.tr("An update was cut off and left its lock behind")),
                    running: () => t(Tr.tr("Lock"), "", Tr.tr("Another program is updating or installing now. Wait for it")),
                    room: () => t(Tr.tr("Room on the disk"), d, Tr.tr("Only %1 free. Clean up first").arg(d)),
                    boot: () => t(Tr.tr("Room for the kernel (/boot)"), d, Tr.tr("Only %1 free. Remove a kernel you do not use").arg(d)),
                    mirrors: () => t(Tr.tr("List of servers"), Tr.tr("Found"), Tr.tr("/etc/pacman.d/mirrorlist names no server")),
                    mirror: () => t(Tr.tr("First server"), Tr.tr("%1 answers").arg(d), Tr.tr("%1 does not answer. Another one may").arg(d)),
                    keys: () => t(Tr.tr("Keys of the packages"), Tr.tr("Found"), Tr.tr("Missing, so every package is refused")),
                    restart: () => t(Tr.tr("Restart"), Tr.tr("Not needed"), Tr.tr("The kernel was updated: restart, or new devices do not work"))
                },
                slow: {
                    processor: () => t(Tr.tr("Processor"), d === ": 0 %" ? Tr.tr("Rests") : d, Tr.tr("%1 takes much of it").arg(d)),
                    memory: () => t(Tr.tr("Memory"), Tr.tr("%1 free").arg(d), Tr.tr("Almost full. Most is used by %1").arg(d)),
                    swap: () => t(Tr.tr("Swap"), Tr.tr("There or not needed"), Tr.tr("None: when the memory is full, programs are closed")),
                    disk: () => t(Tr.tr("Room on the disk"), Tr.tr("%1 free").arg(d), Tr.tr("Only %1 free. Clean up").arg(d)),
                    saving: () => t(Tr.tr("Power mode"), Tr.tr("Not limited"), Tr.tr("Power saver holds the computer back")),
                    heat: () => t(Tr.tr("Heat"), d, Tr.tr("%1: it slows itself down. Clean the fans and let air in").arg(d)),
                    health: () => t(Tr.tr("Health of the disks"), Tr.tr("Good"), Tr.tr("%1 reports faults. Make a backup now").arg(d)),
                    trim: () => t(Tr.tr("Care of the SSD (TRIM)"), Tr.tr("Once a week"), Tr.tr("Off: the disk gets slower with time")),
                    failed: () => t(Tr.tr("Services"), Tr.tr("All run"), Tr.tr("Stopped with an error: %1").arg(d))
                }
            })[area];
        const make = words?.[s.id];
        return make ? make() : { title: s.id, sub: d };
    }

    function didText(area: string, s: var): string {
        const words = ({
                "sound.server": Tr.tr("Started the sound service again."),
                "sound.plugged": Tr.tr("Now plays on %1.").arg(s.detail),
                "sound.muted": Tr.tr("Switched mute off."),
                "sound.quiet": Tr.tr("Set the volume to 40 %."),
                "sound.programs": Tr.tr("Made the muted programs loud again."),
                "sound.microphone": Tr.tr("Switched the microphone on."),
                "network.service": Tr.tr("Started the network service again."),
                "network.switched": Tr.tr("Switched the network on."),
                "network.wifi": Tr.tr("Switched Wi-Fi on."),
                "network.connected": Tr.tr("Connected again."),
                "network.again": Tr.tr("Closed the connection and made it again."),
                "network.names": Tr.tr("Emptied the list of names and asked again."),
                "network.clock": Tr.tr("The clock sets itself now."),
                "bluetooth.service": Tr.tr("Started the Bluetooth service."),
                "bluetooth.power": Tr.tr("Switched Bluetooth on."),
                "bluetooth.connected": Tr.tr("Connected %1.").arg(s.detail),
                "printer.service": Tr.tr("Started the print service."),
                "printer.paused": Tr.tr("The printer goes on printing."),
                "printer.refuses": Tr.tr("The printer takes documents again."),
                "screen.dark": Tr.tr("Set the brightness to 50 %."),
                "updates.lock": Tr.tr("Removed the lock that was left behind."),
                "updates.keys": Tr.tr("Set the keys of the packages up again."),
                "slow.saving": Tr.tr("Switched the power mode to balanced."),
                "slow.trim": Tr.tr("The SSD is looked after once a week now.")
            })[`${area}.${s.did}`] ?? s.did;
        return s.ok ? words : Tr.tr("%1: could not be repaired.").arg(root.steps.find(t => t.fix === s.did)?.title ?? s.did);
    }

    // --- Cleaning by itself ---

    // { on, every, thumbnails, caches, bin, downloads }: ages in days, 0 is never
    property var rules: ({})
    property var lastClean: ({})
    // What would go now: [{ id, size, count, names, title }]; null: not looked yet
    property var toClean: null
    readonly property real toCleanSize: (root.toClean ?? []).filter(i => i.id !== "downloads").reduce((n, i) => n + i.size, 0)
    property var packagesAlone: null
    property real logs: 0
    readonly property bool cleaning: cleaner.running === "run" || cleaner.running === "logs"
    property string cleanError: ""

    readonly property var cleanRules: [
        { key: "thumbnails", title: Tr.tr("Small previews of pictures"), sub: Tr.tr("Not used for this long") },
        { key: "caches", title: Tr.tr("Temporary files of programs"), sub: Tr.tr("Of programs not used for this long. Downloaded models stay") },
        { key: "bin", title: Tr.tr("What is in the bin"), sub: Tr.tr("Gone for good after this long") },
        { key: "downloads", title: Tr.tr("Files in Downloads"), sub: Tr.tr("Not touched for this long: they go to the bin") }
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
            root.available = said.ok || said.error !== "No answer";
            if (!said.ok)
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
            root.cleanError = said.ok ? (said.errors ?? []).length > 0 ? Tr.tr("Could not be removed: %1").arg(said.errors.join(", ")) : "" : root.explain(said.error);
            root.loadClean();
            if (args[0] === "run")
                root.storage?.look();
        }, null);
    }

    function setRule(key: string, value: var): void {
        // At once on the page; the file follows
        root.rules = Object.assign({}, root.rules, { [key]: value });
        root.cleanDo(["set", key, value === true ? "on" : value === false ? "off" : String(value)]);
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
    readonly property string level: !root.target ? "off" : root.running ? "running" : root.last.error || root.backup.late || root.tested.error ? "bad" : root.last.time ? "good" : "new"
    readonly property string sentence: {
        if (root.ready && !root.backup.tool)
            return Tr.tr("Backups need the package restic, which is not installed.");
        switch (root.level) {
        case "off":
            return Tr.tr("There is no backup. If the disk fails, your files are gone.");
        case "running":
            return root.progress.part > 0 ? Tr.tr("Copying: %1 %, %2 files").arg(Math.floor(root.progress.part * 100)).arg(root.progress.files ?? 0) : Tr.tr("Looking for what is new...");
        case "bad":
            return root.last.error ? root.explain(root.last.error) : root.tested.error ? Tr.tr("The backup could not be read back: %1").arg(root.explain(root.tested.error)) : Tr.tr("There was no backup for a while.");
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
    readonly property string lastText: root.last.time ? [root.when(root.last.time), Tr.tr("%1 files, %2").arg(root.last.files).arg(root.size(root.last.size)), Tr.tr("%1 new").arg(root.size(root.last.added)), root.last.skipped > 0 ? Tr.tr("%1 could not be read").arg(root.last.skipped) : ""].filter(Boolean).join(" · ") : Tr.tr("Never")
    readonly property string testText: root.testing ? Tr.tr("Reading back...") : root.tested.time ? root.tested.good ? Tr.tr("%1: a part and one whole file were read back and are right").arg(root.when(root.tested.time)) : root.explain(root.tested.error) : Tr.tr("Not tried yet. It happens by itself once a month")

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

    // A word of backup.py, or the text of a program
    function explain(word: string): string {
        return ({
                restic: Tr.tr("Backups need the package restic, which is not installed."),
                rclone: Tr.tr("Shared folders need the package rclone, which is not installed."),
                none: Tr.tr("Choose a place first."),
                away: Tr.tr("The backup place is not there. Plug the disk in or open the folder; it goes on by itself."),
                gone: Tr.tr("There is no backup at that place any more."),
                reach: Tr.tr("The other computer does not answer."),
                ssh: Tr.tr("The server does not know this computer. Once, in a terminal: ssh-copy-id USER@SERVER"),
                hostkey: Tr.tr("The server is not the one it was before. If that is right, remove its old key with ssh-keygen -R SERVER"),
                password: Tr.tr("That is not the password of this backup."),
                secret: Tr.tr("The password is not known here any more. Set the place up again with it."),
                short: Tr.tr("At least 8 characters."),
                address: Tr.tr("This address is not right."),
                write: Tr.tr("Nothing can be written there."),
                full: Tr.tr("The backup place is full."),
                locked: Tr.tr("Another backup is running there."),
                busy: Tr.tr("It is already running."),
                folders: Tr.tr("None of the chosen folders is there."),
                unreadable: Tr.tr("A file could not be read back."),
                different: Tr.tr("A file that was read back is not the same."),
                notthere: Tr.tr("It is not in this copy."),
                newer: Tr.tr("The settings were written by a newer version."),
                stopped: ""
            })[word] ?? word;
    }

    function when(seconds: real): string {
        const then = new Date(seconds * 1000);
        const today = new Date();
        const days = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate()) - new Date(then.getFullYear(), then.getMonth(), then.getDate())) / 86400000);
        const time = Qt.formatTime(then, "hh:mm");
        return days === 0 ? Tr.tr("today, %1").arg(time) : days === 1 ? Tr.tr("yesterday, %1").arg(time) : root.date(then);
    }

    function loadBackup(): void {
        helper.call(["status"], said => {
            root.available = said.ok || said.error !== "No answer";
            if (said.ok)
                root.backup = said;
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error);
            root.loadBackup();
        }, null);
    }

    function setPlan(key: string, value: var): void {
        root.act(["set", key, value === true ? "on" : value === false ? "off" : String(value)]);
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

    // done(existing) when it worked: true when there were copies already
    function connect(target: var, password: string, secret: string, done: var): void {
        if (root.connecting)
            return;
        root.error = "";
        root.connecting = true;
        setup.text = JSON.stringify({ target, password, secret });
        setup.done = done;
        setup.running = true;
    }

    // It lives on without the shell
    function start(): void {
        root.error = "";
        Quickshell.execDetached(["python3", "-B", `${root.folder}/backup.py`, "run"]);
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
            root.error = said.ok ? "" : root.explain(said.error);
            done(said);
        }, null);
    }

    // --- Getting files back ---

    // The file whose versions are shown: { path, folder, now, versions: [{ copy, time, size, same }] }
    property var file: null
    // What is in a copy: { copy, path, entries }
    property var shown: null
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
        root.shown = null;
        root.file = { path, folder: false, now: null, versions: null };
        root.ask(["versions", path], said => {
            if (root.file?.path === path)
                root.file = said.ok ? said : { path, folder: false, now: null, versions: [] };
        });
    }

    function browse(copy: string, path: string): void {
        root.restored = "";
        root.ask(["browse", copy, path], said => {
            if (said.ok)
                root.shown = said;
        });
    }

    // how: "here" (what is there gets another name), "beside", "look"
    function restore(copy: string, path: string, how: string): void {
        root.restored = "";
        root.ask(["restore", copy, path, how], said => {
            if (!said.ok)
                return;
            if (how === "look")
                Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, said.path]);
            else
                root.restored = said.path;
        });
    }

    // `muda care versions PATH` leaves the path here and opens the page
    function takeWanted(): bool {
        wanted.reload();
        try {
            const got = JSON.parse(wanted.text());
            if (Date.now() / 1000 - got.time > 30 || got.time === wanted.taken)
                return false;
            wanted.taken = got.time;
            root.versions(got.path);
            return true;
        } catch (e) {
            return false;
        }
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

    // Written once a second by the run itself, and gone when it ends: a folder has to be watched, so it is read while a page is open
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.watchers > 0
        onTriggered: progressFile.reload()
    }

    FileView {
        id: progressFile

        function take(text: string): void {
            const was = root.running;
            try {
                root.progress = JSON.parse(text);
            } catch (e) {
                root.progress = {};
            }
            if (was && !root.running) {
                root.copies = null;
                root.loadBackup();
            }
        }

        path: root.watchers > 0 ? `${root.runtime}/backup.json` : ""
        printErrors: false
        onLoaded: take(text())
        onLoadFailed: take("")
    }

    Process {
        id: setup

        property string text: ""
        property var done: null
        property var said: null

        command: ["python3", "-B", `${root.folder}/backup.py`, "setup"]
        stdinEnabled: true
        onStarted: {
            setup.said = null;
            write(setup.text);
            setup.text = "";
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: text => setup.said = JSON.parse(text)
        }
        onExited: { // qmllint disable signal-handler-parameters
            stdinEnabled = true;
            root.connecting = false;
            root.error = setup.said?.ok ? "" : root.explain(setup.said?.error ?? "failed");
            root.copies = null;
            root.loadBackup();
            if (setup.said?.ok)
                setup.done?.(setup.said.existing);
        }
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
