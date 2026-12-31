import QtQuick
import "places.js" as Places
import "steps.js" as Steps

// The installer as the owner of the computer sees it. It knows and changes nothing by itself: os/installer/Live.qml gives it
// what muda-install, NetworkManager and the PC say, os/test/ui-shots.qml made-up values.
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
    // The button had no focus while it waited
    onVerdictChanged: if (root.verdict && root.at === "check") Qt.callLater(root.begin)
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
    property var later: []
    property var fetching: null
    property var fault: ({ text: "", changed: false, changes: "" })
    signal install
    signal restart
    // Try Muda first: the window goes away, the icon on the desktop brings it back
    signal leave
    onLeave: root.Window.window?.close()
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
        if (event.event === "step") {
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

    // Enter goes on, or to the next field while something is missing
    function enter(): void {
        if (!root.wrong && root.at !== "check" && root.at !== "work")
            root.forward();
        else if (root.wrong)
            root.move(true);
    }
    function move(on: bool): void {
        (root.Window.activeFocusItem ?? root).nextItemInFocusChain(on)?.forceActiveFocus();
    }
    property bool starting: true
    property Item before: null
    // The chosen answer or the first field of a page has the keyboard
    function begin(): void {
        const stops = [];
        const look = item => {
            if (!item.visible)
                return;
            if (item.activeFocusOnTab)
                stops.push(item);
            for (const child of item.children)
                look(child);
        };
        root.starting = true;
        if (content.item && !["key", "fault", "hardware"].includes(root.at))
            look(content.item);
        (stops.find(s => s.chosen) ?? stops[0] ?? (root.wrong ? root : next)).forceActiveFocus();
        Qt.callLater(() => root.starting = false);
    }

    // How long the last button is held, 0 to 1
    property real held: 0
    property bool holding
    property bool tooShort
    onHoldingChanged: if (root.holding) root.tooShort = false; else if (root.at === "check" && root.held < 1) root.tooShort = true

    NumberAnimation {
        target: root
        property: "held"
        running: root.holding
        from: 0
        to: 1
        duration: 3000
        onFinished: {
            root.install();
            root.go(1);
            root.holding = false;
        }
        onStopped: if (root.at === "check") root.held = 0
    }

    focus: true
    onAtChanged: {
        root.holding = root.tooShort = false;
        root.held = 0;
        if (root.at === "check") {
            root.verdict = null;
            root.verify();
        }
        Qt.callLater(root.begin);
    }
    onChoosingChanged: Qt.callLater(root.begin)
    Component.onCompleted: Qt.callLater(root.begin)
    Window.onActiveFocusItemChanged: {
        // Not when the window itself comes to the front
        if (!root.starting && root.before)
            T.keys = !hand.active;
        root.before = root.Window.activeFocusItem;
        // What has the keyboard is in sight
        const item = root.Window.activeFocusItem;
        for (let up = item; up; up = up.parent) {
            if (up !== content)
                continue;
            const top = item.mapToItem(content, 0, 0).y;
            scroll.contentY = Math.max(0, Math.min(Math.max(scroll.contentY, top + item.height + 20 - scroll.height), top - 30));
        }
    }
    Keys.onReturnPressed: e => e.isAutoRepeat || root.enter()
    Keys.onEnterPressed: e => e.isAutoRepeat || root.enter()
    Keys.onEscapePressed: root.back()
    Keys.onUpPressed: root.move(false)
    Keys.onDownPressed: root.move(true)

    Shortcut {
        sequences: ["Shift+F10", "Ctrl+Alt+T"]
        onActivated: root.terminal(root.at === "work")
    }

    width: 1920
    height: 1080

    // Above everything, so that it sees each press; it takes none away
    Item {
        anchors.fill: parent
        z: 1

        PointHandler {
            id: hand

            onActiveChanged: if (active) T.keys = false
        }
    }

    Image {
        anchors.fill: parent
        source: "room.jpg"
        fillMode: Image.PreserveAspectCrop
    }
    Rectangle {
        id: box

        // A narrow screen has no picture at the side; what is still too big gets smaller as a whole
        anchors.centerIn: parent
        width: side.visible ? 1280 : 872
        height: Math.max(720, Math.min(800, root.height - 32))
        scale: Math.min(1, (root.width - 32) / width, (root.height - 32) / height)
        radius: 40
        color: "#1c1c1d"
        border.color: "#22ffffff"

        // The same picture as in the boot menu, on the same side
        Item {
            id: side

            visible: root.width >= 1200
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 20
            width: 400
            height: parent.height - 40

            Image {
                anchors.fill: parent
                // Its round corners are in the picture: not cropped
                source: "side.png"
            }
            // On the page of the disks the steps lie over it
            Rectangle {
                visible: root.at === "disks"
                anchors.fill: parent
                radius: 24
                color: "#e6161617"

                Words {
                    id: heading

                    x: 24
                    y: 26
                    text: T.tr("What will happen")
                    font.pixelSize: 20
                    font.weight: Font.Medium
                }
                Flickable {
                    x: 24
                    width: parent.width - 48
                    anchors.top: heading.bottom
                    anchors.topMargin: 18
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 112
                    contentHeight: steps.height
                    contentY: Math.max(0, contentHeight - height)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Todo {
                        id: steps

                        says: root.says.length ? root.says : [{ none: true, text: ["Nothing yet. Choose a part at the left and then a button."] }]
                    }
                }
            }
            Undo {
                app: root
                visible: root.at === "disks" && root.past.length > 0
                x: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 62
            }
            Words {
                id: word

                visible: root.at !== "disks"

                anchors.horizontalCenter: parent.horizontalCenter
                y: 292
                text: "muda"
                font.pixelSize: 84
                font.weight: 640
                font.letterSpacing: -2
                style: Text.Raised
                styleColor: "#55000000"
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 34
                spacing: 6

                Repeater {
                    model: root.steps.length - 2

                    Rectangle {
                        required property int index

                        width: index === root.number ? 34 : 12
                        height: 4
                        radius: 2
                        color: index <= root.number ? "#ffffff" : "#59ffffff"
                    }
                }
            }
        }

        Item {
            id: page

            x: 64
            y: 64
            width: 744
            height: parent.height - 64 - 48

            Column {
                id: head

                width: parent.width
                spacing: 8

                Words {
                    text: T.tr(root.step.title)
                    font.pixelSize: 34
                    font.weight: 600
                    font.letterSpacing: -.6
                }
                Words {
                    width: parent.width
                    text: T.tr(root.step.sub)
                    color: "#a5a5aa"
                    font.pixelSize: 16
                }
            }
            Flickable {
                id: scroll

                anchors.top: head.bottom
                anchors.topMargin: 30
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 62
                width: parent.width
                contentHeight: content.height
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                clip: interactive

                Loader {
                    id: content

                    width: parent.width
                    onLoaded: scroll.contentY = 0
                    sourceComponent: ({ language: language, network: network, hardware: hardware, programs: programs, disk: disk, disks: parts, storage: storage, protect: protect, you: you, key: key, check: check, work: work, ready: ready, fault: fault })[root.at]
                }
            }
            // More below
            Rectangle {
                anchors.right: scroll.right
                anchors.rightMargin: -14
                y: scroll.y + scroll.visibleArea.yPosition * scroll.height
                width: 4
                height: scroll.visibleArea.heightRatio * scroll.height
                visible: scroll.interactive
                radius: 2
                color: "#59ffffff"
            }

            // What to do next
            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 46
                visible: root.at !== "work"

                Link {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (root.number > 0 || root.choosing !== "") && root.at !== "ready" && root.at !== "fault"
                    text: T.tr("Back")
                    font.pixelSize: 16
                    onClicked: root.back()
                }
                Link {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.at === "language" && !root.choosing
                    text: T.tr("Test this computer")
                    font.pixelSize: 16
                    onClicked: root.testComputer()
                }
                Link {
                    id: aside

                    anchors.right: next.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: ["language", "network", "fault"].includes(root.at) && !root.choosing
                    text: T.tr(root.at === "language" ? "Try Muda first" : root.at === "fault" ? "Restart" : "Skip")
                    font.pixelSize: 16
                    onClicked: if (root.at === "fault") root.restart(); else if (root.at === "network") root.go(1); else root.leave()
                }
                Words {
                    anchors.right: aside.visible ? aside.left : next.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!root.wrong && !root.wrong.field || root.tooShort
                    text: root.tooShort ? T.tr("Keep it pressed for 3 seconds") : root.wrong?.text ?? ""
                    color: "#c4c4c8"
                    font.pixelSize: 14
                }
                Rectangle {
                    id: next

                    anchors.right: parent.right
                    width: Math.max(root.at === "check" ? 230 : 132, says.implicitWidth + 48)
                    height: 46
                    radius: 10
                    opacity: root.wrong ? .35 : 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "#ffffff"
                        }
                        GradientStop {
                            position: 1
                            color: "#c9c9ce"
                        }
                    }

                    // Fills while it is held
                    Rectangle {
                        visible: root.holding
                        width: Math.max(20, parent.width * root.held)
                        height: parent.height
                        radius: 10
                        color: "#8f8f95"
                    }
                    Words {
                        id: says

                        anchors.centerIn: parent
                        text: T.tr(({ check: "Hold to install", ready: "Restart", fault: "Try again" })[root.at] ?? "Next")
                        color: "#141415"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    activeFocusOnTab: !root.wrong
                    Keys.onPressed: e => {
                        if (e.isAutoRepeat || ![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(e.key))
                            return;
                        e.accepted = true;
                        if (root.at === "check")
                            root.holding = true;
                        else
                            root.enter();
                    }
                    Keys.onReleased: e => {
                        if (!e.isAutoRepeat)
                            root.holding = false;
                    }
                    onActiveFocusChanged: if (!activeFocus) root.holding = false

                    Ring {
                        border.color: "#141415"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.wrong
                        onPressed: root.holding = root.at === "check"
                        onReleased: root.holding = false
                        onCanceled: root.holding = false
                        onClicked: if (root.at !== "check" && root.at !== "work") root.forward()
                    }
                }
            }
        }
        // Last for the Tab key
        Link {
            x: 64
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: T.tr("Terminal") + (root.at === "work" ? "   " + T.tr("The disks are in use: only look") : "")
            color: "#8f8f94"
            font.pixelSize: 13
            onClicked: root.terminal(root.at === "work")
        }
    }

    Component {
        id: language

        Column {
            spacing: 10

            Repeater {
                model: root.choosing ? [] : [["en", "English", "United States, United Kingdom, Ireland…"], ["es", "Español", "España, Latinoamérica"], ["pt", "Português", "Portugal, Brasil"], ["de", "Deutsch", "Deutschland, Österreich, Schweiz"]]

                Choice {
                    required property var modelData

                    title: modelData[1]
                    text: modelData[2]
                    chosen: T.lang === modelData[0]
                    onPicked: T.lang = modelData[0]
                }
            }
            Repeater {
                model: root.choosing ? [] : [["keyboard", "Keyboard"], ["zone", "Time"]]

                Item {
                    id: row

                    required property var modelData

                    width: parent.width
                    height: 34

                    Words {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: T.tr(row.modelData[1])
                        color: "#a5a5aa"
                    }
                    Words {
                        x: 150
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData[0] === "zone" ? Places.zones.find(z => z.value === root.timezone)?.name ?? root.timezone : root.keyboardName
                    }
                    Link {
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: T.tr("Change")
                        color: "#c4c4c8"
                        onClicked: root.choosing = row.modelData[0]
                    }
                }
            }
            Loader {
                active: root.choosing !== ""
                visible: active
                width: parent.width
                sourceComponent: Column {
                    spacing: 14

                    Search {
                        label: T.tr(root.choosing === "zone" ? "Search the nearest big city" : "Search your keyboard")
                        entries: root.choosing === "zone" ? Places.zones : Places.keyboards
                        at: root.choosing === "zone" ? root.timezone : root.keyboard
                        onPicked: value => {
                            if (root.choosing === "keyboard") {
                                root.pickedKeyboard = value;
                                return;
                            }
                            root.pickedZone = value;
                            root.choosing = "";
                        }
                    }
                    Field {
                        visible: root.choosing === "keyboard"
                        label: T.tr("Try it here: accents, @ and the signs of your password")
                        hint: root.keyboardName
                    }
                }
            }
        }
    }
    Component {
        id: network

        Column {
            spacing: 10

            Choice {
                fixed: true
                visible: root.net !== "list"
                title: T.tr(({ searching: "Looking for networks…", none: "No Wi-Fi found", cable: "Connected by cable" })[root.net] ?? "")
                text: T.tr(({ searching: "This takes a few seconds.", none: "Use a cable or your phone by USB, or skip this step.", cable: "There is nothing to do here." })[root.net] ?? "")
                chosen: root.net === "cable"
            }
            Repeater {
                model: root.net === "list" ? root.networks : []

                Choice {
                    id: one

                    required property var modelData
                    readonly property string status: chosen ? root.joining : ""

                    title: modelData.name
                    text: T.tr(({ connecting: "Connecting…", wrong: "Wrong password. Type it again", failed: "It did not connect. Try again, or choose another", portal: "Connected. This network wants you to sign in on a page first", online: "Connected" })[status] ?? modelData.text)
                    chosen: root.wifi === modelData.name
                    mark: status === "wrong" || status === "failed" ? "!" : status === "connecting" ? "…" : "✓"
                    onPicked: root.wifi = modelData.name

                    Column {
                        visible: one.chosen && (one.modelData.secured && one.status !== "online" || one.status === "portal")
                        y: 10
                        width: parent.width
                            spacing: 8

                        Field {
                            id: secret

                            onVisibleChanged: if (visible) Qt.callLater(secret.input.forceActiveFocus)
                            visible: one.modelData.secured
                            label: T.tr("Password")
                            hint: T.tr("Keyboard: %1", root.keyboardName)
                            secret: true
                            value: root.wifiPassword
                            onTyped: t => {
                                root.wifiPassword = t;
                                root.joining = "";
                            }
                        }
                        Wrong { wrong: root.wrong; fields: ["wifi"] }
                        Link {
                            visible: one.status === "portal"
                            text: T.tr("Open the page")
                            onClicked: Qt.openUrlExternally("http://detectportal.firefox.com/canonical.html")
                        }
                    }
                }
            }
        }
    }
    Component {
        id: hardware

        Column {
            spacing: 10

            Choice {
                fixed: true
                title: root.pc?.name ?? T.tr("One moment")
                text: !root.pc ? "" : T.tr(root.pc.laptop ? "Laptop" : "Desktop PC") + ", " + T.tr(root.pc.known ? "found in the list of devices" : "not in the list of devices")
                chosen: true

                Column {
                    y: 10
                    width: parent.width

                    Repeater {
                        model: root.pc?.parts ?? []

                        Item {
                            id: part

                            required property var modelData

                            width: parent.width
                            height: 54

                            Words {
                                y: 4
                                text: T.tr(part.modelData.name)
                            }
                            Column {
                                x: 210
                                spacing: 2

                                Words {
                                    width: part.width - 210
                                    elide: Text.ElideRight
                                    wrapMode: Text.NoWrap
                                    text: T.tr(part.modelData.what)
                                }
                                Words {
                                    text: T.tr(part.modelData.how)
                                    color: "#8f8f94"
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }
                }
            }
            Words {
                topPadding: 6
                width: parent.width
                visible: !root.pc?.known
                text: T.tr("A computer that is not in the list works too, with the general drivers. It can be added later with one small file.")
                color: "#a5a5aa"
            }
            Choice {
                many: true
                title: T.tr("Tell Muda by itself whether it worked")
                text: T.tr("The step that failed, the model of this PC, its graphics card and Wi-Fi chip. No names, no files. It goes to a public box at ntfy.sh that anybody can read, and that service sees your internet address.")
                chosen: root.reports
                onPicked: root.reports = !root.reports
            }
        }
    }
    Component {
        id: programs

        Column {
            id: list

            function flip(id: string): void {
                root.choices = root.choices.includes(id) ? root.choices.filter(c => c !== id) : [...root.choices, id];
            }

            spacing: 10

            Choice {
                fixed: true
                title: T.tr("Always there")
                text: T.tr("LibreWolf (protected browser), Files, Terminal, Photos, Video, Calculator, Kate and Zed")
            }
            Repeater {
                model: root.offers

                Choice {
                    required property var modelData

                    title: T.tr(modelData.name)
                    text: T.tr(modelData.text)
                    many: true
                    chosen: root.choices.includes(modelData.id)
                    onPicked: list.flip(modelData.id)
                }
            }
        }
    }
    component DiskCard: Choice {
        id: card

        required property var modelData

        title: `${modelData.name}, ${root.human(modelData.size)}`
        text: `${T.tr(modelData.how)}. ${root.content(modelData)}`

        Column {
            width: parent.width
            spacing: 4

            Words {
                visible: card.off
                width: parent.width
                text: T.tr(card.modelData.whole || card.modelData.beside)
                color: "#a5a5aa"
                font.pixelSize: 14
            }
            Words {
                text: T.tr("Serial number %1", card.modelData.serial || "–")
                color: "#8f8f94"
                font.pixelSize: 12
            }
        }
    }
    Component {
        id: disk

        Column {
            spacing: 12

            Repeater {
                model: root.usable.length > 1 || root.usable.length && !root.home ? root.disks : []

                DiskCard {
                    off: !!modelData.whole && !!modelData.beside
                    chosen: !off && modelData.serial === root.homeId
                    onPicked: {
                        root.homeSerial = modelData.serial;
                        Qt.callLater(() => scroll.contentY = Math.max(0, scroll.contentHeight - scroll.height));
                    }
                }
            }
            // Nowhere to go: each disk with its reason
            Choice {
                fixed: true
                visible: !root.usable.length
                title: T.tr(!root.found && !root.blind ? "Looking at the disks…" : root.blind || root.disks.length ? "None of the disks can be used" : "No disk was found")
                text: root.blind ? T.tr(root.blind) : root.disks.map(d => `${root.called(d)}: ${T.tr(d.whole || d.beside)}`).join("\n")
                chosen: true
                mark: "!"
            }
            Choice {
                visible: !!root.home && !root.home.empty
                title: T.tr(root.home?.windows ? "Beside Windows" : "Beside what is there")
                text: !root.canBeside && root.mayShrink ? T.tr("There is no free space of 60 GB or more on this disk.") : root.canBeside ? T.tr(root.shrink ? "Windows gets smaller by %1 and keeps its files. You choose at every start." : root.home.windows ? "Windows and all your files stay. Uses the %1 that are free. You choose at every start." : "All files stay. Uses the %1 that are free. You choose at every start.", root.human(root.room * 1e9)) : root.home?.gaps.length === 0 || root.room < 60 ? T.tr("There is no free space of 60 GB or more on this disk, and Muda never makes other parts smaller by itself.") : T.tr(root.home?.beside ?? "")
                chosen: !root.custom && root.beside && root.canBeside
                off: !root.canBeside
                onPicked: {
                    root.custom = false;
                    root.beside = true;
                }

                Words {
                    visible: text !== "" && !root.canBeside && root.room < 60 && !!root.home?.windows
                    y: 10
                    width: parent.width
                    text: root.mayShrink && !root.space?.why && !root.cramped ? "" : (root.space?.why || root.cramped || root.big?.cannot.resize ? T.tr(root.space?.why || root.cramped || root.big.cannot.resize) + ".  " : "") + T.tr("To make space:  1. Start Windows.  2. Right-click Start, Disk Management.  3. Right-click C:, Shrink Volume, at least 60000 MB.  4. Leave the new space empty and start this USB again.")
                    font.pixelSize: 14
                }
                Link {
                    visible: !root.canBeside && root.mayShrink && !root.space?.why && !root.cramped
                    y: 10
                    text: T.tr(root.measuring ? "Looking how small Windows can get. This takes up to a minute" : "Make room for me: Windows gets smaller, its files stay")
                    onClicked: {
                        if (root.measuring)
                            return;
                        root.custom = false;
                        root.beside = true;
                        const home = root.homeId;
                        root.measure(root.home, root.big, told => {
                            if (root.homeId !== home)
                                return;
                            root.space = told;
                            if (root.spare >= 60e9) {
                                root.size = Math.max(60, Math.floor(root.spare / 2e9));
                                root.shrink = root.size * 1e9 + 2 * Steps.MIB;
                            } else if (!told.why)
                                root.cramped = "There is not enough free space in Windows for that";
                        });
                    }
                }
                Column {
                    visible: root.canBeside
                    width: parent.width

                    DiskBar {
                        parts: root.beside ? root.diskOne : [root.there, { name: T.tr("Free"), size: root.room, tone: "#333336" }]
                    }
                    Item {
                        width: 1
                        height: 10
                    }
                    Words {
                        visible: root.shrink > 0
                        width: parent.width
                        bottomPadding: 10
                        text: T.tr(Steps.danger(root.big)) + "."
                        font.pixelSize: 14
                    }
                    Slide {
                        visible: !root.custom && root.beside && (root.room > 60 || root.shrink > 0)
                        from: 60
                        to: root.shrink ? Math.floor(root.spare / 1e9) : root.room
                        value: root.taken
                        onMoved: v => {
                            root.size = v;
                            if (root.shrink)
                                root.shrink = v * 1e9 + 2 * Steps.MIB;
                        }
                    }
                }
            }
            Choice {
                visible: !!root.home
                off: !!root.home?.whole
                title: T.tr("Use the whole disk")
                text: root.home?.whole ? T.tr(root.home.whole) : root.home?.empty ? T.tr("It is empty") : T.tr(root.home?.windows ? "Erases Windows and everything else." : "Erases everything on it.") + " " + root.content(root.home)
                chosen: !root.custom && !root.beside
                onPicked: {
                    root.shrink = 0;
                    root.custom = root.beside = false;
                }

                DiskBar {
                    visible: !root.home?.whole
                    parts: [{ name: "Muda", size: root.all, mine: true, tone: "#ffffff" }]
                }
            }
            Choice {
                title: T.tr("Advanced")
                text: T.tr("Every disk and every part by hand, for who knows them.")
                chosen: root.custom
                onPicked: {
                    root.shrink = 0;
                    root.custom = true;
                }
            }
            Words {
                topPadding: 4
                visible: !!root.home
                text: T.tr("Disk %1", 1) + ":  " + root.called(root.home)
                color: "#c4c4c8"
            }
        }
    }
    Component {
        id: parts

        Disks {
            app: root
            width: parent?.width ?? 0
            height: scroll.height
            aside: side.visible
        }
    }
    Component {
        id: storage

        Column {
            id: list

            readonly property bool several: root.others.length > 1 || !root.other

            spacing: 12

            Choice {
                title: T.tr(list.several ? "Leave them as they are" : "Leave it as it is")
                text: list.several ? T.tr("Nothing on them is touched.") : T.tr("Disk 2, %1. Nothing on it is touched.", root.called(root.other))
                chosen: !root.second
                onPicked: {
                    root.second = false;
                    root.otherSerial = "";
                }
            }
            Repeater {
                model: list.several ? root.others : []

                DiskCard {
                    chosen: root.second && modelData.serial === root.otherId
                    onPicked: {
                        root.otherSerial = modelData.serial;
                        root.second = true;
                    }
                }
            }
            Choice {
                visible: !list.several || root.second
                title: T.tr("Use it for Muda")
                text: root.other?.empty ? T.tr("Disk 2 is empty. The places share its space.") : T.tr("Erases Disk 2.") + " " + root.content(root.other)
                chosen: root.second
                onPicked: root.second = true

                Column {
                    y: 8
                    width: parent.width
                    visible: root.second

                    Repeater {
                        model: root.places.length

                        Item {
                            id: line

                            required property int index
                            readonly property var modelData: root.places[index]

                            width: parent.width
                            height: 46

                            Words {
                                id: name

                                anchors.verticalCenter: parent.verticalCenter
                                text: T.tr(line.modelData.name)
                            }
                            Words {
                                anchors.left: name.right
                                anchors.leftMargin: 12
                                anchors.baseline: name.baseline
                                text: T.tr(line.modelData.text, root.pc?.swap ?? 16)
                                color: "#8f8f94"
                                font.pixelSize: 13
                            }
                            Pick {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                options: [T.tr("Disk %1", 1), T.tr("Disk %1", 2)]
                                at: line.modelData.on
                                onPicked: i => root.place(line.index, i)
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: protect

        Column {
            spacing: 12

            Choice {
                visible: !root.custom
                title: T.tr(root.second ? "Lock both disks" : "Lock the system")
                text: T.tr("You type a password when the PC starts.") + (root.second ? " " + T.tr("Disk 2 then opens by itself.") : root.beside ? " " + T.tr("What is there now stays as it is.") : "")
                chosen: root.lock === "all"
                onPicked: root.lock = "all"
            }
            Choice {
                visible: root.second && !root.custom
                title: T.tr("Lock only Disk 2")
                text: T.tr("The PC starts without asking. Your projects open with the password.")
                chosen: root.lock === "second"
                onPicked: root.lock = "second"
            }
            Choice {
                visible: !root.custom
                title: T.tr("Do not lock")
                text: T.tr("Starts without asking. Anybody with the disk can read your files.")
                chosen: root.lock === "none"
                onPicked: root.lock = "none"
            }
            Item {
                visible: root.locked
                width: parent.width
                height: 60

                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    text: T.tr("Password for the disk")
                }
                Pick {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    options: [T.tr("Same as sign-in"), T.tr("Its own")]
                    at: root.ownPassword ? 1 : 0
                    onPicked: i => root.ownPassword = i === 1
                }
            }
            Words {
                visible: root.locked
                width: parent.width
                text: (root.once ? T.tr("You type it once, when the PC starts, and the desktop opens.") + " " : "") + T.tr("You also get a recovery key. Without the password or the key, nobody can open the disk, not even you.")
                color: "#a5a5aa"
            }
        }
    }
    Component {
        id: you

        Column {
            spacing: 16

            Field { label: T.tr("Your name"); value: root.name; onTyped: t => root.name = t }
            Wrong { wrong: root.wrong; fields: ["name"] }
            Row {
                width: parent.width
                spacing: 16

                Field { id: first; width: (parent.width - 16) / 2; label: T.tr("Password"); hint: T.tr("Keyboard: %1", root.keyboardName); secret: true; value: root.password; onTyped: t => root.password = t }
                Field { width: first.width; label: T.tr("Password again"); secret: true; value: root.again; onTyped: t => root.again = t }
            }
            Wrong { wrong: root.wrong; fields: ["password", "again"] }
            Row {
                visible: root.locked && root.ownPassword
                width: parent.width
                spacing: 16

                Field { width: first.width; label: T.tr("Password for the disk"); hint: T.tr("Keyboard: %1", root.keyboardName); secret: true; value: root.diskPassword; onTyped: t => root.diskPassword = t }
                Field { width: first.width; label: T.tr("Disk password again"); secret: true; value: root.diskAgain; onTyped: t => root.diskAgain = t }
            }
            Wrong { wrong: root.wrong; fields: ["disk", "diskAgain"] }
        }
    }
    Component {
        id: key

        Column {
            id: paper

            // Covered while it is typed again, so that it comes from the paper and not from the screen
            readonly property bool covered: root.confirmed !== "" || again.input.activeFocus

            spacing: 26

            Grid {
                width: parent.width
                columns: 4
                spacing: 10

                Repeater {
                    model: root.recovery.split("-")

                    Rectangle {
                        id: group

                        required property int index
                        required property string modelData

                        width: (parent.width - 30) / 4
                        height: 78
                        radius: 10
                        color: "#0affffff"
                        border.color: "#1cffffff"

                        Words {
                            x: 14
                            y: 10
                            text: group.index + 1
                            color: "#8f8f94"
                            font.pixelSize: 13
                        }
                        Words {
                            x: 14
                            y: 34
                            text: paper.covered ? "••••••••" : group.modelData
                            font.family: "monospace"
                            font.pixelSize: 22
                        }
                    }
                }
            }
            Column {
                width: parent.width
                spacing: 10

                Field { id: again; width: 357; label: T.tr("Type group %1 from what you wrote down", root.asked); value: root.confirmed; onTyped: t => root.confirmed = t }
                Wrong { wrong: root.wrong; fields: ["key"] }
                Link {
                    visible: paper.covered
                    text: T.tr("Show the key again")
                    font.pixelSize: 14
                    onClicked: {
                            again.input.focus = false;
                            root.confirmed = "";
                        }
                }
            }
        }
    }
    Component {
        id: check

        Column {
            spacing: 12

            Choice {
                fixed: true
                visible: !!root.job
                title: T.tr("What will happen")
                chosen: root.says.some(s => s.loses)
                mark: "!"

                Todo {
                    y: 8
                    says: [...root.says.filter(s => s.first), ...root.says.filter(s => s.loses && !s.first), ...root.says.filter(s => !s.loses)]
                }
            }
            Choice {
                fixed: true
                visible: !root.custom
                title: T.tr("Will be erased")
                text: [root.beside ? null : root.home, root.second ? root.other : null].filter(d => d).map(d => `${T.tr("%1, serial number %2", `${d.name}, ${root.human(d.size)}`, d.serial)}${d.windows ? T.tr(", with Windows") : ""}. ${root.content(d)}`).join("\n") || T.tr("Nothing")
                chosen: !root.beside || root.second
                mark: "!"
            }
            Choice {
                fixed: true
                readonly property var kept: root.job ? root.now.filter(d => d.partitions.some(p => !p.fresh) || !root.job.steps.some(t => t.disk === d.serial)) : root.now.filter(d => d === root.home ? root.beside : d !== root.other || !root.second)

                visible: kept.length > 0
                title: T.tr("Stays as it is")
                // Of a disk with steps, each part whose files are still there
                text: kept.map(d => root.job?.steps.some(t => t.disk === d.serial) ? T.tr("%1 on %2", d.partitions.filter(p => !p.fresh).map(p => `${p.label || T.tr(p.what)} (${root.human(p.size)})`).join(", "), root.named(d)) : `${root.called(d)}. ${root.content(d)}`).join("\n")
            }
            Choice {
                fixed: true
                visible: !root.custom
                title: T.tr("Muda")
                text: T.tr("%1 on %2", root.human((root.beside ? root.taken : root.all) * 1e9), root.named(root.home)) + (root.moved.length ? ".  " + T.tr("On %1: %2", root.named(root.other), root.moved.map(n => T.tr(n)).join(", ")) : "")

                DiskBar {
                    parts: root.diskOne
                }
            }
            Choice {
                fixed: true
                visible: !root.custom
                title: T.tr("Lock")
                text: T.tr(({ all: root.second ? "Both disks, with a password at the start" : "The system, with a password at the start", second: "Only Disk 2", none: "None. The files can be read by anybody with the disk" })[root.lock])
            }
            Choice {
                fixed: true
                title: T.tr("Programs that come too")
                text: root.offers.filter(o => root.choices.includes(o.id)).map(o => `${T.tr(o.name)}: ${T.tr(o.text)}`).join("\n") || T.tr("Nothing")
            }
            Choice {
                visible: root.risky
                many: true
                title: T.tr("I have a copy of my files")
                text: T.tr(Steps.danger(root.now.reduce((all, d) => all.concat(d.partitions), []).find(p => p.windows && root.job?.steps.some(s => s.do === "resize" && Steps.same(s.part, p.part))))) + "."
                chosen: root.copied
                onPicked: root.copied = !root.copied
            }
        }
    }
    Component {
        id: work

        Column {
            topPadding: 26
            spacing: 18

            Words {
                text: `${root.percent} %`
                font.pixelSize: 84
                font.weight: 600
                font.letterSpacing: -2
            }
            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: "#26ffffff"

                Rectangle {
                    width: parent.width * root.percent / 100
                    height: 8
                    radius: 4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "#8f8f95"
                        }
                        GradientStop {
                            position: 1
                            color: "#ffffff"
                        }
                    }
                }
            }
            Column {
                id: list

                // As the steps of muda-install are called
                readonly property var ids: ["verify", "disks", "copy", "drivers", "account", "start"]

                topPadding: 26
                spacing: 13

                Repeater {
                    model: ["Checking the USB", "Preparing the disk", "Copying the system", "Drivers and programs for this PC", "Your account", "Start menu"]

                    Row {
                        id: line

                        required property int index
                        required property string modelData
                        readonly property int ahead: index - list.ids.indexOf(root.doing)

                        spacing: 12

                        Words {
                            width: 16
                            text: line.ahead < 0 ? "✓" : line.ahead === 0 ? "•" : ""
                            font.pixelSize: 16

                            SequentialAnimation on opacity {
                                running: line.ahead === 0
                                loops: Animation.Infinite
                                alwaysRunToEnd: true

                                NumberAnimation {
                                    to: 0.2
                                    duration: 700
                                }
                                NumberAnimation {
                                    to: 1
                                    duration: 700
                                }
                            }
                        }
                        Words {
                            text: T.tr(line.modelData)
                            color: line.ahead > 0 ? "#6e6e73" : line.ahead === 0 ? "#ffffff" : "#b9b9bc"
                            font.pixelSize: 16
                        }
                    }
                }
            }
            Words {
                readonly property var names: ({ lists: "Fetching the list of programs", programs: "Fetching programs", driver: "Fetching the driver of the graphics card" })

                visible: root.fetching !== null
                width: parent.width
                text: !root.fetching ? "" : !root.fetching.what ? T.tr("Installing what was fetched") : `${T.tr(names[root.fetching.what])}: ${(root.fetching.size / 1e6).toFixed(1)} MB. ` + T.tr("At most %1 min more, the rest comes later by itself.").replace("%1", root.fetching.minutes)
                color: "#b9b9bc"
                font.pixelSize: 14
                wrapMode: Text.WordWrap
            }
        }
    }
    Component {
        id: ready

        Column {
            spacing: 12

            Choice {
                fixed: true
                visible: root.keepsWindows
                title: T.tr("Muda or Windows")
                text: T.tr("A menu asks you at every start. Windows is as it was.")
            }
            Choice {
                fixed: true
                visible: root.locked
                title: T.tr(root.custom || root.lock === "all" ? "First the password of the disk" : "Disk 2 is locked")
                text: T.tr(root.custom || root.lock === "all" ? "The PC asks for it before anything else." : "It asks for its password when you open it.") + " " + T.tr("Keep the recovery key in a safe place, not in this PC.")
            }
            Choice {
                fixed: true
                title: T.tr(root.once ? "Then the desktop opens" : root.locked && (root.custom || root.lock === "all") ? "Then sign in" : "Sign in")
                text: T.tr("At the first start you choose how Muda looks.")
            }
            Choice {
                fixed: true
                visible: root.later.length > 0
                title: T.tr("Still to come")
                text: root.later.map(t => T.tr(t)).join("\n")
            }
        }
    }
    Component {
        id: fault

        Column {
            spacing: 12

            Choice {
                fixed: true
                title: T.tr("What happened")
                text: T.tr(root.fault.text)
                chosen: true
                mark: "!"
            }
            Choice {
                fixed: true
                title: T.tr("Your disks")
                text: T.tr(root.fault.changes)
            }
            Choice {
                fixed: true
                visible: Boolean(root.told?.id)
                title: root.told?.sent ? T.tr("The report was sent, number %1", root.told.id) : T.tr("The report goes out as soon as there is internet, number %1", root.told?.id ?? "")

                Small {
                    y: 8
                    text: T.tr(sentBytes.visible ? "Hide it" : root.told?.sent ? "See what was sent" : "See what will be sent")
                    onClicked: sentBytes.visible = !sentBytes.visible
                }
                Words {
                    id: sentBytes

                    y: 56
                    visible: false
                    width: parent.width
                    text: root.told?.body ?? ""
                    textFormat: Text.PlainText
                    color: "#a5a5aa"
                    font.pixelSize: 14
                }
            }
            HandOut {
                width: parent.width
                wait: root.report ? "" : T.tr("One moment")
                warning: T.tr("The text below goes to a public box on the internet that forgets it after some hours. Nothing else is sent.")
                said: root.reportSaid
                sticks: root.sticks
                onFindSticks: root.findSticks()
                onSave: where => root.saveReport(where)
                onSend: root.sendReport()
            }
            Choice {
                fixed: true
                visible: root.report !== ""
                title: T.tr("What is saved or sent, without names and numbers of yours")
                text: root.report
            }
        }
    }
}
