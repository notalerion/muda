// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick
import "places.js" as Places
import "steps.js" as Steps

// What the owner has answered, what the PC and muda-install have said, and the plan that comes out of it. Draws nothing.
Item {
    id: root

    property string at: "language"
    readonly property var steps: [
        { id: "language", title: "Choose your language", sub: "Keyboard and time follow it. You can change them below." },
        { id: "network", title: "Connect to the internet", sub: "Not needed to install. Updates and drivers come later if you skip it." },
        { id: "hardware", title: root.pc && !root.pc.known ? "Your PC" : "Muda knows this PC", sub: "Only what this PC has gets installed. Nothing for other computers." },
        { id: "disk", title: "Where should Muda go?", sub: "Nothing is written before you confirm it on the last page." },
        { id: "disks", title: "Your disks", sub: "Nothing is written here. All steps are done together after the last page." },
        { id: "storage", title: root.others.length > 1 ? "You have more disks" : "You have a second disk", sub: "Muda can keep big things there, so the system disk stays free." },
        { id: "protect", title: root.custom ? "Password for what is locked" : "Lock your files?", sub: "A locked disk cannot be read by anybody who takes it out of the PC." },
        { id: "you", title: "Who is using this PC?", sub: "You need the password to sign in and to change the system." },
        { id: "key", title: "Your recovery key", sub: "It opens the disk when you forget the password. Write it down or take a photo, not on this PC." },
        { id: "programs", title: "What will you do with it?", sub: "One program for each job, nothing twice. More can come later." },
        { id: "check", title: "Ready to install", sub: "Please read this once. It is the last step before the disk is changed." },
        { id: "work", title: "Installing Muda", sub: "You can leave. It says so here when it is ready, nothing restarts by itself." },
        { id: "ready", title: "Muda is ready", sub: "Take out the USB, then restart." },
        { id: "fault", title: "It did not work", sub: "Muda is not installed yet." }
    ].filter(s => s.id === "key" ? root.locked : s.id === "disks" ? root.custom : s.id === "protect" ? !root.custom || root.locked : s.id !== "storage" || !root.custom && !root.shrink && root.others.length)

    // The answers; order() makes the plan of them
    property bool beside: true
    property int size: 1e6
    // From "muda-install disks"; null until it was there once
    property var found: null
    readonly property var disks: root.found ?? []
    // Why the disks cannot be read
    property string blind
    // The third way: each part by hand. The answers of "muda-install steps", one for each click, and the one that counts
    property bool custom
    property var past: []
    // The disks changed below the steps: why they do not fit any more
    property string stale
    // Windows made smaller for the easy way, in bytes: 0 is not, and what "muda-install room" says of it
    property real shrink
    property var space: null
    property var made: null
    property string cramped
    readonly property var job: root.custom ? root.past[root.past.length - 1] ?? null : root.shrink ? root.made : null
    readonly property var says: root.job ? Steps.says(root.disks, root.job, root.human, root.content, root.named) : []
    // One question at a time: { steps, mounts } or { room, lock }; the answer goes to `reply`
    property bool asking
    signal ask(question: var)
    signal gauge(serial: string, part: string)
    property var waiting: null
    property var measuring: null

    function send(question: var, then: var): void {
        root.waiting = then;
        root.asking = true;
        root.ask(question);
    }
    function reply(answer: var): void {
        const then = root.waiting;
        root.waiting = null;
        root.asking = false;
        then?.(answer);
        if (root.late) {
            const disks = root.late;
            root.late = null;
            root.seen(disks);
        }
        if (root.wish !== root.wished)
            root.arrange();
    }
    function measure(disk: var, part: var, then: var): void {
        root.measuring = then;
        root.gauge(disk.serial, part.id);
    }
    function measured(told: var): void {
        const then = root.measuring;
        root.measuring = null;
        then?.(told);
    }
    // What the easy way with a smaller Windows needs, asked again when the size or the lock changes
    readonly property string wish: root.shrink && root.big && !root.custom ? JSON.stringify({ room: { disk: root.homeId, part: root.big.part, size: Steps.whole(root.big.size - root.shrink) }, lock: root.lock !== "none" }) : ""
    property string wished
    onWishChanged: {
        root.made = null;
        arranger.restart();
    }
    function arrange(): void {
        if (root.asking)
            return;
        root.wished = root.wish;
        root.made = null;
        root.cramped = "";
        if (root.wish)
            root.send(JSON.parse(root.wish), told => {
                if (told.ok)
                    root.made = told;
                else
                    root.cramped = told.why;
            });
    }
    Timer {
        id: arranger

        interval: 300
        onTriggered: root.arrange()
    }
    // The disks as they will be
    readonly property var now: root.job?.disks ?? root.disks
    // The Windows part that can give some space, and how much: only measured when it is wanted
    readonly property var big: root.disks.find(d => d.serial === root.homeId)?.partitions.filter(p => p.windows).sort((a, b) => b.size - a.size)[0] ?? null
    readonly property real spare: root.big && root.space && !root.space.why ? Steps.whole(root.big.size - root.space.min) : 0
    readonly property bool mayShrink: !!root.big && !root.big.cannot.resize && root.big.used !== null && root.big.size - root.big.used > 90e9
    readonly property string homeId: root.home?.serial ?? ""
    readonly property string otherId: root.other?.serial ?? ""
    // The password of the disk also signs in (muda-install, one_password)
    readonly property bool once: !root.ownPassword && (root.custom ? root.now.some(d => d.partitions.some(p => p.use === "/" && p.lock)) : root.lock === "all")
    readonly property bool locked: root.custom ? root.now.some(d => d.partitions.some(p => p.fresh && p.lock && p.use !== "swap")) : root.lock !== "none"
    readonly property bool keepsWindows: root.custom ? root.now.some(d => d.windows) : root.beside && Boolean(root.home?.windows)
    // The live system does these; the disks are read again after each: set `disks` anew
    signal terminal(looking: bool)
    signal gparted
    signal refresh

    // A click of the page Advanced; then(why) gets the reason when it is not possible, and nothing changed
    function add(step: var, then: var): void {
        if (root.asking)
            return then("One moment");
        root.stale = "";
        root.send(Steps.ask(root.job ?? { steps: [], mounts: [] }, step), told => {
            if (told.ok)
                root.past = [...root.past, told];
            then(told.ok ? "" : told.why);
        });
    }
    function undo(count: int): void {
        root.stale = "";
        root.past = root.past.slice(0, -count);
    }
    // They came while a question was open
    property var late: null
    // The disks, read again after the terminal, GParted or a fault
    function seen(disks: var): void {
        const same = JSON.stringify(disks) === JSON.stringify(root.found);
        root.blind = "";
        if (same)
            return;
        if (root.asking) {
            root.late = disks;
            return;
        }
        root.found = disks;
        root.space = null;
        root.shrink = 0;
        const job = root.past[root.past.length - 1];
        if (job)
            root.send({ steps: job.steps, mounts: job.mounts }, told => {
                // Those of before were made for other disks
                root.past = told.ok ? [told] : [];
                root.stale = told.ok ? "" : told.why;
            });
    }
    // Those that Muda can go to, the chosen one, and the other one that can keep big things
    // The cards speak of the disks as they are, never of the steps
    readonly property var usable: root.disks.filter(d => !d.beside || !d.whole)
    property string homeSerial
    property string otherSerial
    readonly property var home: root.usable.find(d => d.serial === root.homeSerial) ?? (root.usable.length === 1 && !root.homeSerial ? root.usable[0] : null)
    readonly property var others: root.disks.filter(d => d !== root.home && !d.second)
    readonly property var other: root.others.find(d => d.serial === root.otherSerial) ?? (root.others.length === 1 && !root.otherSerial ? root.others[0] : null)
    property bool second: false
    property string lock: "all"
    property bool ownPassword: false
    property string name
    property string password
    property string again
    property string diskPassword
    property string diskAgain
    // "searching", "list", "none" or "cable"
    property string net: "searching"
    // [{ name, text, secured }]
    property var networks: []
    property string wifi
    property string wifiPassword
    // The chosen one: "", "connecting", "wrong", "failed", "portal" or "online"
    property string joining
    onWifiChanged: {
        root.wifiPassword = "";
        root.joining = "";
    }
    signal join(name: string, password: string)

    function joined(result: string): void {
        if (root.joining !== "connecting")
            return;
        root.joining = result;
        if (result === "online" && root.at === "network")
            root.go(1);
    }
    // From "muda-install key"
    property string recovery
    // One group of it is typed again: this one
    readonly property int asked: 1 + Math.floor(Math.random() * 8)
    property string confirmed
    // Time and keyboard follow the language until one is chosen by hand
    readonly property var speech: Places.languages[T.lang]
    property string pickedZone
    property string pickedKeyboard
    // Where the PC is, once the internet tells
    property string foundZone
    readonly property string timezone: root.pickedZone || root.foundZone || root.speech.zone
    readonly property string country: Places.zones.find(z => z.value === root.timezone)?.country ?? root.speech.country
    readonly property string language: `${T.lang}_${root.speech.countries.split(" ").includes(root.country) ? root.country : root.speech.country}.UTF-8`
    readonly property string keyboard: root.pickedKeyboard || (root.speech.keyboards[root.language.slice(3, 5)] ?? root.speech.keyboard)
    readonly property string keyboardName: Places.keyboards.find(k => k.value === root.keyboard)?.name ?? root.keyboard
    // The list that is open on the language page: "", "keyboard" or "zone"
    property string choosing
    property var choices: []
    readonly property var offers: [
        { id: "code", name: "Programming", text: "Java 21 (Adoptium), Rust, Python, Node, Git tools" },
        { id: "office", name: "Office", text: "LibreOffice: texts, tables and slides" },
        { id: "studio", name: "Pictures and video", text: "GIMP, Kdenlive and OBS Studio" }
    ]
    // From "muda-install hardware"
    property var pc: null
    property var places: [
        { id: "projects", name: "Projects", text: "Code and work", on: 1 },
        { id: "machines", name: "Virtual machines", text: "Windows programs too", on: 1 },
        { id: "backups", name: "Backups", text: "Copies of the system disk", on: 1 },
        { id: "memory", name: "Extra memory", text: "%1 GB, only when the RAM is full", on: 1 }
    ]
    readonly property var moved: root.second ? root.places.filter(p => p.on === 1).map(p => p.name) : []
    readonly property bool canBeside: !!root.home && (!root.home.beside || root.shrink > 0)
    // The biggest free part, in bytes and in GB, and what Muda takes of it
    readonly property var gap: (root.home?.gaps ?? []).reduce((best, g) => g.size > (best?.size ?? 0) ? g : best, null)
    readonly property int room: Math.floor((root.shrink || (root.gap?.size ?? 0)) / 1e9)
    readonly property int taken: Math.max(60, Math.min(root.size, root.room))
    readonly property int all: Math.round((root.home?.size ?? 0) / 1e9)
    readonly property var there: ({ name: root.home?.windows ? "Windows" : T.tr("In use"), size: root.all - root.room, tone: "#5b5b61" })
    readonly property var diskOne: root.beside ? [root.there, { name: "Muda", size: root.taken, mine: true, tone: "#ffffff" }].concat(root.taken < root.room ? [{ name: T.tr("Free"), size: root.room - root.taken, tone: "#333336" }] : []) : [{ name: "Muda", size: root.all, mine: true, tone: "#ffffff" }]

    function human(size: real): string {
        return T.human(size);
    }
    function twin(disk: var): string {
        return root.disks.some(d => d.serial !== disk?.serial && d.name === disk?.name) ? T.tr(", serial number %1", disk.serial) : "";
    }
    function named(disk: var): string {
        return disk ? disk.name + root.twin(disk) : "";
    }
    function called(disk: var): string {
        return disk ? `${disk.name}, ${root.human(disk.size)}${root.twin(disk)}` : "";
    }
    // What would be lost with it
    function content(disk: var): string {
        const parts = (disk?.partitions ?? []).filter(p => p.size > 1073741824).map(p => T.tr(p.what) + (p.label ? ` “${p.label}”` : "") + ` (${root.human(p.size)})`);
        return !disk || disk.empty ? T.tr("It is empty") : T.tr("On it: %1", parts.join(", ") || T.tr(disk.partitions.length ? "no files that are known" : disk.bare));
    }
    function place(index: int, on: int): void {
        root.places = root.places.map((p, i) => i === index ? Object.assign({}, p, { on: on }) : p);
        // Nothing left for the second disk: it is not erased for nothing
        if (root.places.every(p => p.on === 0))
            root.second = false;
    }
    function go(by: int): void {
        const next = root.steps[root.number + by];
        if (next)
            root.at = next.id;
    }

    // The plan for "muda-install check" and "run". No password is in it
    function order(): var {
        const about = { format: 1, ownPassword: root.locked && root.ownPassword, name: root.name.trim(), language: root.language, keyboard: root.keyboard, timezone: root.timezone, choices: root.choices, reports: root.reports };
        const id = d => ({ serial: d.serial, size: d.size, table: d.table });
        if (root.job) {
            const { steps, mounts, erase } = root.job;
            return Object.assign(about, { system: { mode: "custom" }, steps, mounts, erase, disks: root.disks.filter(d => [...steps, ...mounts].some(s => s.disk === d.serial)).map(id), copy: true });
        }
        const system = { disk: id(root.home), mode: root.beside ? "beside" : "whole" };
        if (root.beside)
            Object.assign(system, { start: root.gap.start, size: root.taken >= root.room ? root.gap.size : Steps.whole(root.taken * 1e9) });
        const second = root.second ? { disk: id(root.other), places: root.places.filter(p => p.on === 1).map(p => p.id) } : null;
        return Object.assign(about, { system, second, erase: [root.beside ? null : root.home, root.second ? root.other : null].filter(d => d).map(d => d.serial), lock: root.lock });
    }
    // For the standard input of "run", never anywhere else
    function secrets(): var {
        return Object.assign({ password: root.password }, root.locked && root.ownPassword ? { disk: root.diskPassword } : {}, root.locked ? { recovery: root.recovery } : {});
    }
    // The last page: "muda-install check" looks at the disks once more. null until it has
    property var verdict: null
    signal verify
    // Files of a part that changes its size can be lost with the power: the last button waits for this
    readonly property bool risky: !!root.job && root.job.steps.some(s => s.do === "resize")
    property bool copied
    onRiskyChanged: root.copied = false

    // Why it does not go on yet: { field, text }
    readonly property var wrong: root.at === "you" ? root.wrongYou() : root.at === "key" ? root.wrongKey() : root.at === "disk" ? root.wrongDisk() : root.at === "disks" ? root.wrongParts() : root.at === "check" ? root.wrongPlan() : root.at === "network" ? root.wrongNet() : null

    function wrongPlan(): var {
        return !root.verdict ? { text: T.tr("Looking at the disks once more…") } : !root.verdict.ok ? { text: T.tr(root.verdict.why) } : root.risky && !root.copied ? { text: T.tr("First the copy of your files") } : null;
    }
    function wrongNet(): var {
        if (root.net !== "list")
            return root.net === "cable" ? null : { text: "" };
        if (!root.wifi)
            return { text: T.tr("Choose a network, or skip") };
        if (root.joining === "connecting")
            return { text: "" };
        return root.networks.find(n => n.name === root.wifi)?.secured && !root.joining.match(/online|portal/) && root.wifiPassword.length < 8 ? { field: "wifi", text: T.tr("The password has at least 8 signs") } : null;
    }
    function wrongParts(): var {
        return root.stale ? { text: T.tr("The disks have changed, the steps were taken away: %1", T.tr(root.stale)) } : root.asking ? { text: "" } : !root.job ? { text: T.tr("Choose where Muda goes") } : root.job.missing.length ? { text: T.tr(root.job.missing[0]) } : null;
    }
    function wrongDisk(): var {
        if (root.custom)
            return null;
        if (root.shrink)
            return root.made ? null : { text: T.tr(root.cramped) };
        return !root.home ? { text: root.usable.length ? T.tr("Choose a disk") : "" } : (root.beside ? root.home.beside : root.home.whole) ? { text: T.tr("Choose where Muda goes") } : null;
    }
    function wrongKey(): var {
        const typed = root.confirmed.trim().toLowerCase();
        if (root.recovery && typed === root.recovery.split("-")[root.asked - 1])
            return null;
        return { field: "key", text: typed.length < 8 ? T.tr("It goes on when the group is right") : T.tr("This is not group %1. Compare it with what you wrote down", root.asked) };
    }
    function wrongYou(): var {
        const two = (first, second, one, other) => !first ? { field: one, text: T.tr("Choose a password") } : !second ? { field: other, text: T.tr("Type the password once more") } : first !== second ? { field: other, text: T.tr("The two passwords are not the same") } : null;
        if (!root.name.trim())
            return { field: "name", text: T.tr("Type your name") };
        if (/[:,=]/.test(root.name))
            return { field: "name", text: T.tr("A name cannot have a colon, a comma or an equals sign") };
        return two(root.password, root.again, "password", "again") ?? (root.locked && root.ownPassword ? two(root.diskPassword, root.diskAgain, "disk", "diskAgain") : null);
    }

    // What "muda-install run" tells, one object a line
    property int percent
    property string doing: "verify"
    property var jobs: []
    property var later: []
    property var fetching: null
    property var fault: ({ text: "", changed: false, changes: "" })
    signal install
    signal restart
    // Try Muda first: the window goes away, the icon on the desktop brings it back
    signal leave
    property bool reports
    property var told: null
    property string report
    property string reportSaid
    property var sticks: []
    signal findSticks
    signal saveReport(where: string)
    signal sendReport
    signal testComputer
    // The disks are read again before the next try
    signal retry

    function tell(event: var): void {
        root.percent = event.percent ?? root.percent;
        if (event.event === "steps")
            root.jobs = event.steps;
        else if (event.event === "step") {
            root.doing = event.id;
            root.fetching = null;
        } else if (event.event === "fetch")
            root.fetching = event;
        else if (event.event === "later")
            root.later = [...root.later, event.text];
        else if (event.event === "error")
            root.fault = event;
        if (event.event === "done" || event.event === "error")
            root.at = event.event === "done" ? "ready" : "fault";
    }
    function back(): void {
        if (root.at === "language")
            root.choosing = "";
        else if (!["work", "ready", "fault"].includes(root.at))
            root.go(-1);
    }
    function forward(): void {
        if (root.at === "language" && root.choosing) {
            root.choosing = "";
            return;
        }
        if (root.at === "ready")
            return root.restart();
        if (root.at === "network" && root.net === "list" && root.joining !== "online" && root.joining !== "portal") {
            root.joining = "connecting";
            return root.join(root.wifi, root.wifiPassword);
        }
        if (root.at !== "fault")
            return root.go(1);
        root.retry();
        root.percent = 0;
        root.doing = "verify";
        root.later = [];
        root.reportSaid = "";
        root.told = null;
        root.at = "disk";
    }

    readonly property int number: root.steps.findIndex(s => s.id === root.at)
    readonly property var step: root.at === "language" && root.choosing ? ({ keyboard: { title: "Your keyboard", sub: "It is used for your passwords too." }, zone: { title: "Your time", sub: "The clock follows the place you choose." } })[root.choosing] : root.steps[root.number] ?? root.steps[0]
    // The disk of this page is gone
    onNumberChanged: if (root.number < 0) Qt.callLater(() => root.at = "disk")

    // Another disk is another question
    onHomeIdChanged: {
        root.shrink = 0;
        root.space = null;
        root.cramped = "";
        root.second = false;
        root.otherSerial = "";
        root.beside = true;
        const gone = !root.homeId;
        if (gone && !root.custom && root.number > root.steps.findIndex(s => s.id === "disk") && !["work", "ready", "fault"].includes(root.at))
            root.at = "disk";
    }
    onOtherIdChanged: root.second = false
    onSecondChanged: {
        if (root.second && root.places.every(p => p.on === 0))
            root.places = root.places.map(p => Object.assign({}, p, { on: 1 }));
        if (!root.second && root.lock === "second")
            root.lock = "all";
    }
}
