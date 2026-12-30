import QtQuick
import "places.js" as Places
import "steps.js" as Steps

// The installer as the owner of the computer sees it. This is the look only: it shows made-up values and touches nothing.
Item {
    id: root

    property string at: "language"
    readonly property var steps: [
        { id: "language", title: "Choose your language", sub: "Keyboard and time follow it. You can change them below." },
        { id: "network", title: "Connect to the internet", sub: "Not needed to install. Updates and drivers come later if you skip it." },
        { id: "hardware", title: "Muda knows this PC", sub: "Only what this PC has gets installed. Nothing for other computers." },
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
    ].filter(s => s.id === "key" ? root.locked : s.id === "disks" ? root.custom : s.id === "protect" ? !root.custom || root.locked : s.id !== "storage" || !root.custom && root.other)

    // The answers. Later this is the plan that muda-install gets.
    property bool beside: true
    property int size: 1e6
    // From "muda-install disks"
    property var disks: [
        { name: "Samsung SSD 980", serial: "EXAMPLE-1", table: "", size: 1000204886016, gpt: true, why: "", empty: false, windows: true, whole: "", second: "", beside: "",
            partitions: [{ id: "a1", start: 1048576, what: "Start files", label: "", size: 104857600, fs: "fat32", used: 33000000, starts: true, use: "" }, { id: "a2", start: 105906176, what: "Windows files", label: "Windows", size: 619093950464, fs: "ntfs", used: 412000000000, windows: true, cannot: { delete: "", format: "", resize: "" }, use: "" }], gaps: [{ start: 619199856640, size: 381003563008 }] },
        { name: "Crucial P3", serial: "EXAMPLE-2", table: "", size: 2000398934016, gpt: true, why: "", empty: false, windows: false, whole: "", second: "", beside: "It has no free space of 60 GB or more. Windows can make some: Disk Management, Shrink",
            partitions: [{ id: "b1", start: 1048576, what: "Windows files", label: "Photos", size: 1199999877120, fs: "ntfs", used: 940000000000, cannot: { delete: "", format: "", resize: "" }, use: "" }, { id: "b2", start: 1200000925696, what: "Windows files", label: "Games", size: 800396476416, fs: "ntfs", used: 610000000000, cannot: { delete: "", format: "", resize: "" }, use: "" }], gaps: [] }
    ]
    // The third way: each part by hand. Its steps in order, and Windows made smaller for the easy way, in bytes
    property bool custom
    property var todo: []
    property real shrink
    property var shrunk: null
    readonly property var plan: root.custom ? root.todo : root.shrink && root.shrunk ? [{ do: "resize", disk: root.shrunk.disk, part: root.shrunk.id, size: Steps.whole(root.shrunk.size - root.shrink) }] : []
    readonly property var result: Steps.play(root.disks, root.plan, root.human, root.content)
    // For "muda-install steps" and the plan
    readonly property var request: root.custom ? Steps.request(root.disks, root.todo) : root.plan.length ? Steps.request(root.disks, [...root.plan, { do: "usual", disk: root.shrunk.disk, start: root.gap?.start ?? -1, lock: root.lock !== "none", id: 1 }]) : null
    // The disks as they will be
    readonly property var now: root.result.disks
    // The Windows part that can give some space, as it is now
    readonly property var big: root.disks.find(d => d.serial === root.homeId)?.partitions.find(p => p.windows) ?? null
    readonly property real spare: root.big && !(root.big.cannot?.resize ?? "") ? Steps.whole(root.big.size - Steps.smallest(root.big)) : 0
    readonly property string homeId: root.home?.serial ?? ""
    readonly property string otherId: root.other?.serial ?? ""
    readonly property bool locked: root.custom ? root.now.some(d => d.partitions.some(p => p.lock && p.use !== "swap")) : root.lock !== "none"
    readonly property bool keepsWindows: root.custom ? root.now.some(d => d.windows) : root.beside && Boolean(root.home?.windows)
    // The live system does these; the disks are read again after each: set `disks` anew
    signal terminal(looking: bool)
    signal gparted
    signal refresh

    // Gives the reason when the step is not possible; then it is not in the list
    function add(step: var): string {
        const todo = [...root.todo, step];
        const why = Steps.play(root.disks, todo, root.human, root.content).why;
        if (!why)
            root.todo = todo;
        return why;
    }
    // Those that Muda can go to, the chosen one, and the other one that can keep big things
    // The cards speak of the disks as they are, never of the steps of Advanced
    readonly property var cards: root.custom ? root.disks : root.now
    readonly property var usable: root.cards.filter(d => !d.beside || !d.whole)
    property string homeSerial
    property string otherSerial
    readonly property var home: root.usable.find(d => d.serial === root.homeSerial) ?? root.usable[0] ?? null
    readonly property var others: root.cards.filter(d => d !== root.home && !d.second)
    readonly property var other: root.others.find(d => d.serial === root.otherSerial) ?? root.others[0] ?? null
    property bool second: false
    property string lock: "all"
    property bool ownPassword: false
    property string name
    property string password
    property string again
    property string diskPassword
    property string diskAgain
    // "searching", "list", "none" or "cable"
    property string net: "list"
    property var networks: [
        { name: "Home", text: "Secured, strong signal", secured: true },
        { name: "Library", text: "Open, asks you to sign in on a page", secured: false },
        { name: "Phone", text: "Secured, weak signal", secured: true }
    ]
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
    // Stands in for the network until that is joined to it: remove it then
    Timer {
        interval: 1200
        running: root.joining === "connecting"
        onTriggered: root.joined(root.networks.find(n => n.name === root.wifi)?.secured ? "online" : "portal")
    }
    // From "muda-install key"
    property string recovery: "cbdefghi-jklnrtuv-bdfhjlru-cegiknvt-tvrnlkji-hgfedbcu-nrtbcdgk-ijuvfelh"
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
    property var choices: ["code"]
    readonly property var parts: [
        { name: "Graphics", what: "AMD Radeon 680M and NVIDIA RTX 3050", how: "Both drivers, the strong card only when needed" },
        { name: "Wi-Fi and Bluetooth", what: "MediaTek MT7922", how: "Works already" },
        { name: "Special keys", what: "M1 to M5 and the Fn row, 19 keys", how: "Volume, fans, light, microphone" },
        { name: "Keyboard light", what: "Four zones", how: "Colors and effects in Settings" },
        { name: "Fans and battery", what: "Quiet, balanced, performance", how: "Charging can stop at 80 %" }
    ]
    property var places: [
        { name: "Projects", text: "Code and work", on: 1 },
        { name: "Virtual machines", text: "Windows programs too", on: 1 },
        { name: "Backups", text: "Copies of the system disk", on: 1 },
        { name: "Extra memory", text: "16 GB, only when the RAM is full", on: 1 }
    ]
    readonly property var moved: root.second ? root.places.filter(p => p.on === 1).map(p => p.name) : []
    readonly property bool canBeside: !!root.home && !root.home.beside
    // The biggest free part, in bytes and in GB, and what Muda takes of it
    readonly property var gap: (root.home?.gaps ?? []).reduce((best, g) => g.size > (best?.size ?? 0) ? g : best, null)
    readonly property int room: Math.floor((root.gap?.size ?? 0) / 1e9)
    readonly property int taken: Math.max(60, Math.min(root.size, root.room))
    readonly property int all: Math.round((root.home?.size ?? 0) / 1e9)
    readonly property var there: ({ name: root.home?.windows ? "Windows" : T.tr("In use"), size: root.all - root.room, tone: "#5b5b61" })
    readonly property var diskOne: root.beside ? [root.there, { name: "Muda", size: root.taken, mine: true, tone: "#ffffff" }].concat(root.taken < root.room ? [{ name: T.tr("Free"), size: root.room - root.taken, tone: "#333336" }] : []) : [{ name: "Muda", size: root.all, mine: true, tone: "#ffffff" }]

    function human(size: real): string {
        return T.human(size);
    }
    function called(disk: var): string {
        const twin = root.disks.some(d => d.serial !== disk?.serial && d.name === disk?.name && d.size === disk.size);
        return disk ? `${disk.name}, ${root.human(disk.size)}` + (twin ? T.tr(", serial number %1", disk.serial) : "") : "";
    }
    // What would be lost with it
    function content(disk: var): string {
        const parts = (disk?.partitions ?? []).filter(p => p.size > 1073741824).map(p => T.tr(p.what) + (p.label ? ` “${p.label}”` : "") + ` (${root.human(p.size)})`);
        return !disk || disk.empty ? T.tr("It is empty") : T.tr("On it: %1", parts.join(", ") || T.tr("no files that are known"));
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

    // Why it does not go on yet: { field, text }
    readonly property var wrong: root.at === "you" ? root.wrongYou() : root.at === "key" ? root.wrongKey() : root.at === "disk" ? root.wrongDisk() : root.at === "disks" || root.at === "check" && root.result.why ? root.wrongParts() : root.at === "network" ? root.wrongNet() : null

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
        const text = root.result.why ? [root.result.why] : Steps.lacks(root.now);
        return text ? { text: T.tr(...text) } : null;
    }
    function wrongDisk(): var {
        if (root.custom)
            return null;
        return !root.home ? { text: "" } : (root.beside ? root.home.beside : root.home.whole) ? { text: T.tr("Choose where Muda goes") } : null;
    }
    function wrongKey(): var {
        const typed = root.confirmed.trim().toLowerCase();
        if (typed === root.recovery.split("-")[root.asked - 1])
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
    property int percent: 64
    property string doing: "copy"
    property var later: []
    property var fault: ({ text: T.tr("The USB is damaged. Make it again"), changed: false, changes: "Nothing was changed. All disks are as they were." })
    signal install
    signal restart
    // Try Muda first: the window goes away, the icon on the desktop brings it back
    signal leave
    onLeave: root.Window.window?.close()
    // The disks are read again before the next try
    signal retry

    function tell(event: var): void {
        root.percent = event.percent ?? root.percent;
        if (event.event === "step")
            root.doing = event.id;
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
        root.at = root.fault.changed ? "disk" : "check";
    }

    readonly property int number: root.steps.findIndex(s => s.id === root.at)
    readonly property var step: root.at === "language" && root.choosing ? ({ keyboard: { title: "Your keyboard", sub: "It is used for your passwords too." }, zone: { title: "Your time", sub: "The clock follows the place you choose." } })[root.choosing] : root.steps[root.number] ?? root.steps[0]
    // The disk of this page is gone
    onNumberChanged: if (root.number < 0) Qt.callLater(() => root.at = "disk")

    // Another disk is another question
    onHomeIdChanged: {
        root.shrink = 0;
        root.second = false;
        root.beside = true;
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
        if (content.item && root.at !== "key")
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

                        says: root.result.says.length ? root.result.says : [{ none: true, text: ["Nothing yet. Choose a part at the left and then a button."] }]
                    }
                }
            }
            Undo {
                app: root
                visible: root.at === "disks" && root.todo.length > 0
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
                title: T.tr("ASUS ROG Strix G15 (G513)")
                text: T.tr("Laptop, found in the list of devices")
                chosen: true

                Column {
                    y: 10
                    width: parent.width

                    Repeater {
                        model: root.parts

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
                text: T.tr("A computer that is not in the list works too, with the general drivers. It can be added later with one small file.")
                color: "#a5a5aa"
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
                model: [
                    { id: "code", name: "Programming", text: "Java 21 (Adoptium), Rust, Python, Node, Git tools" },
                    { id: "office", name: "Office", text: "LibreOffice: texts, tables and slides" },
                    { id: "studio", name: "Pictures and video", text: "GIMP, Kdenlive and OBS Studio" }
                ]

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
    Component {
        id: disk

        Column {
            spacing: 12

            // Nowhere to go: each disk with its reason
            Choice {
                fixed: true
                visible: !root.home
                title: T.tr(root.disks.length ? "None of the disks can be used" : "No disk was found")
                text: root.disks.map(d => `${root.called(d)}: ${T.tr(d.whole || d.beside)}`).join("\n")
                chosen: true
                mark: "!"
            }
            Choice {
                visible: !!root.home && !root.home.empty
                title: T.tr(root.home?.windows ? "Beside Windows" : "Beside what is there")
                text: !root.canBeside && root.spare >= 60e9 ? T.tr("There is no free space of 60 GB or more on this disk.") : root.canBeside ? T.tr(root.home.windows ? "Windows and all your files stay. Uses the %1 that are free. You choose at every start." : "All files stay. Uses the %1 that are free. You choose at every start.", root.human(root.room * 1e9)) : root.home?.gaps.length === 0 || root.room < 60 ? T.tr("There is no free space of 60 GB or more on this disk, and Muda never makes other parts smaller by itself.") : T.tr(root.home?.beside ?? "")
                chosen: !root.custom && root.beside && root.canBeside
                off: !root.canBeside
                onPicked: {
                    root.custom = false;
                    root.beside = true;
                }

                Words {
                    visible: !root.canBeside && root.room < 60 && !!root.home?.windows
                    y: 10
                    width: parent.width
                    text: root.spare >= 60e9 ? "" : (root.big?.cannot?.resize ? T.tr((root.big.cannot?.resize ?? "")) + "  " : "") + T.tr("To make space:  1. Start Windows.  2. Right-click Start, Disk Management.  3. Right-click C:, Shrink Volume, at least 60000 MB.  4. Leave the new space empty and start this USB again.")
                    font.pixelSize: 14
                }
                Link {
                    visible: !root.canBeside && root.spare >= 60e9
                    y: 10
                    text: T.tr("Make room for me: Windows gets smaller, all files stay")
                    onClicked: {
                        root.custom = false;
                        root.beside = true;
                        root.shrunk = { disk: root.homeId, id: root.big.id, size: root.big.size };
                        root.shrink = Math.min(root.spare, Math.max(60e9, root.spare / 2));
                        root.size = Math.round(root.shrink / 1e9);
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
                visible: root.usable.length === 1
                text: T.tr("Disk %1", 1) + ":  " + root.called(root.home)
                color: "#c4c4c8"
            }
            Pick {
                visible: root.usable.length > 1
                options: root.usable.map(d => root.called(d))
                at: root.usable.indexOf(root.home)
                onPicked: i => root.homeSerial = root.usable[i].serial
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
            spacing: 12

            Choice {
                title: T.tr("Leave it as it is")
                text: T.tr("Disk 2, %1. Nothing on it is touched.", root.called(root.other))
                chosen: !root.second
                onPicked: root.second = false
            }
            Pick {
                visible: root.others.length > 1
                options: root.others.map(d => root.called(d))
                at: root.others.indexOf(root.other)
                onPicked: i => root.otherSerial = root.others[i].serial
            }
            Choice {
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
                                text: T.tr(line.modelData.text)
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
                text: T.tr("You also get a recovery key. Without the password or the key, nobody can open the disk, not even you.")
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
                visible: root.custom || root.shrink > 0
                title: T.tr("What will happen")
                chosen: root.result.says.some(s => s.loses)
                mark: "!"

                Todo {
                    y: 8
                    says: [...root.result.says.filter(s => s.first), ...root.result.says.filter(s => s.loses && !s.first), ...root.result.says.filter(s => !s.loses)]
                }
            }
            Choice {
                fixed: true
                visible: !root.custom
                title: T.tr("Will be erased")
                text: [root.beside ? null : root.home, root.second ? root.other : null].filter(d => d).map(d => `${root.called(d)}${d.windows ? T.tr(", with Windows") : ""}. ${root.content(d)}`).join("\n") || T.tr("Nothing")
                chosen: !root.beside || root.second
                mark: "!"
            }
            Choice {
                fixed: true
                readonly property var kept: root.custom ? root.now.filter(d => d.partitions.some(p => !p.fresh) || !root.todo.some(t => t.disk === d.serial)) : root.now.filter(d => d === root.home ? root.beside : d !== root.other || !root.second)

                visible: kept.length > 0
                title: T.tr("Stays as it is")
                // Of a disk with steps, each part whose files are still there
                text: kept.map(d => root.custom && root.todo.some(t => t.disk === d.serial) ? T.tr("%1 on %2", d.partitions.filter(p => !p.fresh).map(p => `${p.label || T.tr(p.what)} (${root.human(p.size)})`).join(", "), d.name) : `${root.called(d)}. ${root.content(d)}`).join("\n")
            }
            Choice {
                fixed: true
                visible: !root.custom
                title: T.tr("Muda")
                text: T.tr("%1 on %2", root.human((root.beside ? root.taken : root.all) * 1e9), root.home?.name) + (root.moved.length ? ".  " + T.tr("On %1: %2", root.other?.name, root.moved.map(n => T.tr(n)).join(", ")) : "")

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
                        }
                        Words {
                            text: T.tr(line.modelData)
                            color: line.ahead > 0 ? "#6e6e73" : line.ahead === 0 ? "#ffffff" : "#b9b9bc"
                            font.pixelSize: 16
                        }
                    }
                }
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
                title: T.tr(root.locked && (root.custom || root.lock === "all") ? "Then sign in" : "Sign in")
                text: T.tr("At the first start you choose how Muda looks.")
            }
            Choice {
                fixed: true
                visible: root.later.length > 0
                title: T.tr("Still to come")
                text: root.later.join("\n")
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
        }
    }
}
