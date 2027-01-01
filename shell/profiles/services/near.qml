// SPDX-License-Identifier: GPL-3.0-or-later
// Phones (modules/near/phone.py, KDE Connect), sending to near devices (modules/near/nearby.py, LocalSend) and files that
// come by Bluetooth (modules/near/bluetooth.py).
// Nothing runs until the user switches it on: a watcher while phones are on, a server while this computer is
// visible or somebody looks for devices. No polling.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    // Mode "strict" of the security keeps everything shut
    property var security: null
    readonly property bool shut: root.security?.mode === "strict"
    property bool bluetoothOn: false

    readonly property string folder: `${Paths.modules}/near`

    // { version, phone, visible, name, folder, takesBluetooth }; `trust` of older files stays in them and is not read
    readonly property alias stored: kept.values
    readonly property alias loaded: kept.settled
    property string error: ""

    function save(part: var): void {
        kept.change(part);
    }

    // A word of the two programs, or the text of the system
    function explain(word: string): string {
        if (word.startsWith("missing:"))
            return Tr.tr("%1 is not installed.").arg(word.slice(8));
        return ({
                off: Tr.tr("The connection to phones is not running."),
                wall: Tr.tr("The firewall was not changed."),
                gone: Tr.tr("The device is no longer there."),
                refused: Tr.tr("The other side said no."),
                pin: Tr.tr("The other device asks for a PIN. Switch it off there, or accept there."),
                busy: Tr.tr("The other device is busy with another transfer."),
                often: Tr.tr("The other device does not take more questions now. Try again in a while."),
                stranger: Tr.tr("Another device answered at that address. Nothing was sent."),
                lost: Tr.tr("The connection was lost."),
                damaged: Tr.tr("A file arrived damaged and was not kept."),
                space: Tr.tr("There is not enough space."),
                file: Tr.tr("A file could not be read."),
                changed: Tr.tr("A file changed while it was sent."),
                many: Tr.tr("Too many files at once."),
                port: Tr.tr("Another program is using the connection."),
                certificate: Tr.tr("The identity of this computer could not be made."),
                loopback: Tr.tr("The virtual camera is missing: install v4l2loopback-dkms and restart."),
                usb: Tr.tr("Connect the phone by USB and allow USB debugging on it."),
                cancelled: "",
                other: Tr.tr("The other device could not take it."),
                taken: Tr.tr("Another program takes the files that come by Bluetooth."),
                receive: Tr.tr("Files by Bluetooth cannot be taken now. Switch it off and on again.")
            })[word] ?? word;
    }

    function size(bytes: real): string {
        return Size.words(bytes);
    }

    // "Send to…" in the right-click menu of the file manager: there until the user takes it out
    property bool menu: false

    onLoadedChanged: {
        root.writeMenu(root.stored.menu === false ? "status" : "on");
        root.syncPhoneDaemon();
    }

    function setMenu(on: bool): void {
        root.save({ menu: on });
        root.writeMenu(on ? "on" : "off");
    }

    function writeMenu(word: string): void {
        menuFile.call([word], said => root.menu = said.text === "on", null);
    }

    HelperProcess {
        id: menuFile

        script: `file://${root.folder}/menu`
        text: true
    }

    // ---- The window: "" (closed), "phone" or "send" ----

    property string window: ""
    // What is to be sent: files, or a text
    property var files: []
    property string text: ""

    function open(page: string): void {
        root.error = "";
        root.window = page === "send" ? "send" : "phone";
    }

    function openSend(files: var): void {
        root.files = [];
        root.text = "";
        root.add(files ?? []);
        root.jobs = root.jobs.filter(root.isOpen);
        root.open("send");
    }

    // Paths or file:// addresses
    function add(files: var): void {
        root.files = [...root.files, ...files.map(f => String(f)).map(f => f.startsWith("file://") ? decodeURIComponent(f.slice(7)) : f)];
    }

    function pickFiles(): void {
        FilePick.ask(Tr.tr("A file to send"), [], f => root.add([f]));
    }

    function close(): void {
        root.window = "";
    }

    // Pages and panels that show phones: also while they are off
    property int holders: 0

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
    }

    // ---- Phones ----

    property var phones: ({})
    property bool hasPaired: false
    readonly property bool lookingAtPhones: root.window === "phone" || root.holders > 0
    readonly property var devices: root.phones.devices ?? []
    readonly property var paired: root.devices.filter(d => d.paired)

    function syncPhoneDaemon(): void {
        if (!root.loaded)
            return;
        if (root.shut || root.stored.phone === false) {
            helper.call(["stop"], null, null);
        } else if (root.stored.phone === true) {
            helper.call(root.lookingAtPhones ? ["start"] : ["start", "--if-paired"], said => {
                root.hasPaired = Boolean(said.paired) || root.paired.length > 0;
            }, null);
        } else if (!root.lookingAtPhones) {
            helper.call(["rest"], said => {
                root.hasPaired = Boolean(said.paired);
            }, null);
        }
    }

    onLookingAtPhonesChanged: {
        if (!root.loaded)
            return;
        if (root.lookingAtPhones) {
            phoneRest.stop();
            if (root.stored.phone === true && !root.shut)
                helper.call(["start"], null, null);
        } else if (root.stored.phone !== true || root.paired.length === 0) {
            phoneRest.restart();
        }
    }

    Timer {
        id: phoneRest

        interval: 3000
        onTriggered: {
            if (!root.lookingAtPhones)
                root.syncPhoneDaemon();
        }
    }
    readonly property var others: root.devices.filter(d => !d.paired)
    // The one in the bar: here and paired
    readonly property var phone: root.paired.find(d => d.here) ?? null
    readonly property bool phoneOn: Boolean(root.phones.running)
    readonly property bool phoneInstalled: root.phones.installed !== false
    readonly property var lacks: root.phones.lacks ?? []
    // The card beside the Start menu of windows: only when the user wants it
    readonly property bool beside: root.stored.beside === true

    function setBeside(on: bool): void {
        root.save({ beside: on });
    }

    // Another firewall runs and nobody opened it for phones. Asking it would want a password, so it is a guess:
    // a phone that is seen, or a door opened here, ends it
    readonly property bool walled: Boolean(root.phones.wall) && !root.stored.opened && root.devices.length === 0

    function openWall(): void {
        root.ask(["open-wall"], said => {
            if (!said.ok)
                return;
            root.save({ opened: true });
            root.search();
        });
    }

    // rows of 0 and 1: where a phone finds the app
    property var qr: []

    function lineOf(d: var): string {
        if (!d.paired)
            return d.asks ? Tr.tr("Wants to connect. Key: %1").arg(d.key) : d.waits ? Tr.tr("Accept it on the device. Key: %1").arg(d.key) : Tr.tr("Not connected yet");
        if (!d.here)
            return Tr.tr("Not in this network now");
        return [d.battery ? (d.battery.charging ? Tr.tr("%1 % · charging") : Tr.tr("%1 %")).arg(d.battery.level) : "", d.signal?.type ?? "", d.notes.length > 0 ? Tr.trN("%n notification", "%n notifications", d.notes.length) : ""].filter(Boolean).join(" · ") || Tr.tr("Connected");
    }

    function iconOf(type: string): string {
        return ({ phone: "smartphone", smartphone: "smartphone", mobile: "smartphone", tablet: "tablet", tv: "tv", laptop: "laptop", web: "language", server: "dns", headless: "terminal" })[type] ?? "computer";
    }

    // What a phone may do, in the order of the page: [{ key, title, sub }]
    readonly property var permissions: [
        { key: "notifications", title: Tr.tr("Notifications"), sub: Tr.tr("Those of the phone appear here") },
        { key: "share", title: Tr.tr("Files and links"), sub: Tr.tr("In both directions") },
        { key: "sftp", title: Tr.tr("Photos and storage"), sub: Tr.tr("This computer may open them") },
        { key: "clipboard", title: Tr.tr("Clipboard"), sub: Tr.tr("What you copy on one is on the other") },
        { key: "mprisremote", title: Tr.tr("Music of the phone"), sub: Tr.tr("Seen and controlled here") },
        { key: "mpriscontrol", title: Tr.tr("Music of this computer"), sub: Tr.tr("Controlled from the phone") },
        { key: "battery", title: Tr.tr("Battery"), sub: "" },
        { key: "connectivity_report", title: Tr.tr("Mobile signal"), sub: "" },
        { key: "findmyphone", title: Tr.tr("Let the phone ring"), sub: "" },
        { key: "telephony", title: Tr.tr("Calls"), sub: Tr.tr("Shows who is calling") },
        { key: "sendnotifications", title: Tr.tr("Send my notifications"), sub: Tr.tr("Those of this computer appear on the phone") },
        { key: "mousepad", title: Tr.tr("Mouse and keyboard"), sub: Tr.tr("The phone controls this computer") },
        { key: "presenter", title: Tr.tr("Presentations"), sub: Tr.tr("The phone changes slides") },
        { key: "systemvolume", title: Tr.tr("Volume of this computer"), sub: Tr.tr("Controlled from the phone") },
        { key: "runcommand", title: Tr.tr("Commands"), sub: Tr.tr("The phone starts commands that you wrote") },
        { key: "lockdevice", title: Tr.tr("Lock"), sub: Tr.tr("The phone locks and unlocks this computer") },
        { key: "sms", title: Tr.tr("Messages (SMS)"), sub: Tr.tr("Read and sent here") },
        { key: "contacts", title: Tr.tr("Contacts"), sub: Tr.tr("Names for calls and messages") }
    ]

    function setPhone(on: bool): void {
        root.error = "";
        root.save({ phone: on });
        root.ask([on ? "start" : "stop"]);
    }

    function ask(args: var, done = null, input = ""): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error);
            done?.(said);
        }, null, input);
    }

    function pair(id: string): void {
        root.ask(["pair", id]);
    }

    readonly property int readingTime: 500
    // { id: { key, since } } of those that want to connect
    property var asking: ({})

    onDevicesChanged: root.asking = root.devices.filter(d => d.asks).reduce((all, d) => Object.assign(all, { [d.id]: root.asking[d.id]?.key === d.key ? root.asking[d.id] : { key: d.key, since: Date.now() } }), {})

    function answerPair(id: string, yes: bool): void {
        const shown = root.asking[id];
        if (!yes)
            root.ask(["refuse", id]);
        else if (shown && Date.now() - shown.since >= root.readingTime)
            root.ask(["accept", id, shown.key]);
    }

    function unpair(id: string): void {
        root.ask(["unpair", id]);
    }

    function ring(id: string): void {
        root.ask(["ring", id]);
    }

    function sendClipboard(id: string): void {
        root.ask(["clipboard", id]);
    }

    function share(id: string, files: var): void {
        root.ask(["share", id, ...files]);
    }

    function pickShare(id: string): void {
        FilePick.ask(Tr.tr("A file for the phone"), [], f => root.share(id, [String(f)]));
    }

    function dismiss(id: string, note: string): void {
        root.ask(["dismiss", id, note]);
    }

    function media(id: string, what: string): void {
        root.ask(["media", id, what]);
    }

    function allow(id: string, key: string, on: bool): void {
        root.ask(["allow", id, key, on ? "on" : "off"]);
    }

    function search(): void {
        root.ask(["search"]);
    }

    function loadQr(): void {
        if (root.qr.length === 0)
            helper.call(["qr"], said => root.qr = said.rows ?? [], null);
    }

    // The storage of the phone in the file manager
    function openFiles(id: string): void {
        root.ask(["files", id], said => {
            if (said.ok && said.places.length > 0)
                Paths.openFolder(said.places[0].path);
        });
    }

    // An answer never stands on a command line
    function reply(id: string, note: string, words: string): void {
        if (words.trim() !== "")
            root.ask(["reply", id, note], null, words);
    }

    readonly property bool webcam: camera.running
    property string webcamName: ""

    function setWebcam(on: bool): void {
        root.error = "";
        camera.running = on;
    }

    // ---- Near devices ----

    // "nobody", "known" or "all"; all ends after ten minutes
    readonly property string visible: root.shut ? "nobody" : allFor.running ? "all" : root.stored.visible === "known" ? "known" : "nobody"
    readonly property string name: root.stored.name || root.hostName
    readonly property string hostName: hostFile.text().trim() || "Linux"
    readonly property string saveFolder: root.stored.folder || `${Quickshell.env("HOME")}/Downloads`
    readonly property var visibleChoices: [
        { text: Tr.tr("Nobody"), value: "nobody" },
        { text: Tr.tr("Known devices"), value: "known" },
        { text: Tr.tr("All, for 10 minutes"), value: "all" }
    ]
    readonly property bool looking: root.window === "send" && !root.shut
    // Time of the end of "all", 0 otherwise
    property real allUntil: 0
    // [{ id, name, model, type, host, known }]
    property var around: []
    // [{ id, name }]
    property var known: []
    // Every transfer, the newest first: [{ id, name, way: in | out, state: waiting | moving | done | error, done, total, files, word }]
    property var jobs: []
    // { id, name, type, known, files, size, names, text } or null
    property var question: null
    property var btDevices: []
    // Everybody something can be sent to: [{ id, name, icon, sub, way: "phone" | "near" | "bluetooth" }]
    readonly property var targets: [
        ...root.paired.filter(d => d.here && d.allowed.share).map(d => {
            const icon = root.iconOf(d.type);
            return { id: d.id, name: d.name, icon, sub: ({ smartphone: Tr.tr("Your phone"), tablet: Tr.tr("Your tablet"), tv: Tr.tr("Your TV") })[icon] ?? Tr.tr("Your computer"), way: "phone" };
        }),
        ...root.around.map(d => ({ id: d.id, name: d.name, icon: root.iconOf(d.type), sub: d.known ? Tr.tr("Known") : d.model, way: "near" })),
        ...(root.window === "send" ? root.btDevices : []).map(d => ({ id: d.id, name: d.name, icon: "bluetooth", sub: Tr.tr("Bluetooth, slower"), way: "bluetooth" }))
    ]

    property var lastSent: ({ id: "", at: 0 })

    // A double click sends once
    function sendTo(target: var): void {
        const before = root.lastSent;
        root.lastSent = { id: target.id, at: Date.now() };
        if (before.id === target.id && root.lastSent.at - before.at < 1000)
            return;
        if (target.way === "phone")
            root.sendPhone(target);
        else if (target.way === "bluetooth")
            root.sendBluetooth(target);
        else
            root.send(target.id);
    }

    function setVisible(to: string): void {
        root.error = "";
        if (to === "all") {
            root.allUntil = Date.now() + allFor.interval;
            allFor.restart();
        } else {
            allFor.stop();
            root.allUntil = 0;
            root.save({ visible: to });
        }
    }

    // The name counts from a new start of the server
    function setName(name: string): void {
        root.save({ name: name.trim() });
        root.restart();
        if (root.phoneOn && name.trim() !== "")
            root.ask(["name", name.trim()]);
    }

    function restart(): void {
        server.renew = server.running;
        Qt.callLater(server.settle);
    }

    function forget(id: string): void {
        if (server.running)
            server.tell({ do: "forget", id: id });
    }

    function send(to: string): void {
        if (root.text === "" && root.files.length === 0)
            return;
        const id = `out-${Date.now()}`;
        server.tell(root.text !== "" ? { do: "send", id: id, to: to, text: root.text } : { do: "send", id: id, to: to, files: root.files });
    }

    // KDE Connect takes the files and shows on the phone how far they are
    function sendPhone(device: var): void {
        const id = `ph-${Date.now()}`, files = root.files;
        helper.call(["share", device.id, ...files], said => root.put({ id, name: device.name, way: "out", files: files.length, state: said.ok ? "done" : "error", word: root.explain(said.error ?? "") }), null);
    }

    function sendBluetooth(device: var): void {
        if (root.files.length === 0 || pusher.busy)
            return;
        const id = `bt-${Date.now()}`;
        root.put({ id, name: device.name, way: "out", state: "waiting", done: 0, total: 1, files: root.files.length });
        pusher.call(["bluetooth-send", device.id, ...root.files], said => root.put(said.ok ? { id, state: "done" } : { id, state: "error", word: root.explain(said.error) }), said => {
            if (said.part !== undefined)
                root.put({ id, state: "moving", done: said.part, total: 1 });
        });
    }

    function cancel(id: string): void {
        if (id.startsWith("bt-")) {
            pusher.stop();
            root.put({ id, state: "error", word: "" });
        } else if (id.startsWith("in-bt-")) {
            receiver.tell({ do: "cancel", id: id });
        } else {
            server.tell({ do: "cancel", id: id });
        }
    }

    function answer(yes: bool, known: bool): void {
        if (!root.question)
            return;
        server.tell({ do: "answer", id: root.question.id, yes: yes, known: known });
        root.question = null;
    }

    function put(job: var): void {
        const old = root.jobs.find(j => j.id === job.id);
        root.jobs = old ? root.jobs.map(j => j.id === job.id ? Object.assign({}, j, job) : j) : [job, ...root.jobs].slice(0, 20);
    }

    function isOpen(job: var): bool {
        return job.state === "moving" || job.state === "waiting";
    }

    function lose(which: var): void {
        root.jobs.filter(j => root.isOpen(j) && which(j)).forEach(j => root.put({ id: j.id, state: "error", word: root.explain("lost") }));
    }

    function questionText(q: var): string {
        if (q.text !== null && q.text !== undefined)
            return q.text;
        const more = q.files - q.names.length;
        return `${root.size(q.size)} · ${q.names.join(", ")}${more > 0 ? " " + Tr.tr("and %1 more").arg(more) : ""}`;
    }

    function questionTitle(q: var): string {
        return q.text !== null && q.text !== undefined ? Tr.tr("%1 wants to send you a text").arg(q.name) : q.files === 1 ? Tr.tr("%1 wants to send you a file").arg(q.name) : Tr.tr("%1 wants to send you %2 files").arg(q.name).arg(q.files);
    }

    function heard(said: var): void {
        switch (said.event) {
        case "devices":
            root.around = said.devices;
            break;
        case "known":
            root.known = said.devices;
            break;
        case "ask":
            root.question = said;
            root.tellQuestion(said, 120000, said.known ? [] : [["known", Tr.tr("Accept and remember")]], what => {
                if (root.question?.id === said.id)
                    root.answer(what !== "no", what === "known");
            });
            break;
        case "asked":
            if (root.question?.id === said.id)
                root.question = null;
            notices.takeBack(said.id);
            break;
        case "job":
            root.put(Object.assign({}, said, { word: root.explain(said.word ?? "") }));
            if (said.state === "done" && said.way === "in")
                root.tellFiles(said);
            break;
        case "text":
            root.tellText(said);
            break;
        case "error":
            root.error = root.explain(said.word);
            break;
        }
    }

    // The question, also when no window is open
    function tellQuestion(q: var, patience: int, more: var, pressed: var): void {
        notices.tell(root.questionTitle(q), root.questionText(q), "document-send", {
            about: q.id,
            options: ["-u", "critical", "-t", String(patience)],
            buttons: [["yes", Tr.tr("Accept")], ...more, ["no", Tr.tr("Decline")]],
            pressed: pressed
        });
    }

    function tellFiles(said: var): void {
        const one = said.files === 1;
        const file = said.path.split("/").pop();
        // What starts a program is only shown in its folder
        const opens = one && /\.(jpe?g|png|gif|webp|heic|avif|bmp|mp4|mkv|webm|mov|mp3|m4a|flac|ogg|opus|wav|pdf|txt|md|docx|xlsx|pptx|odt|ods|odp|epub)$/i.test(file);
        notices.tell(one ? Tr.tr("%1 has arrived").arg(file) : Tr.tr("%1 files have arrived").arg(said.files), Tr.tr("From %1").arg(said.name), "folder-download", {
            buttons: [...(opens ? [["open", Tr.tr("Open")]] : []), ["show", Tr.tr("Show in folder")]],
            pressed: what => what === "open" ? Paths.openFolder(said.path) : Paths.showInFolder(one ? said.path : said.folder)
        });
    }

    function tellText(said: var): void {
        notices.tell(Tr.tr("Text from %1").arg(said.name), said.text.slice(0, 300), "edit-paste", {
            buttons: [["copy", Tr.tr("Copy")]],
            pressed: () => Quickshell.clipboardText = said.text
        });
    }

    Notices {
        id: notices

        app: Tr.tr("Nearby")
    }

    Timer {
        id: allFor

        interval: 600000
        onTriggered: root.allUntil = 0
    }

    component Told: Talker {
        id: told

        required property bool wanted
        property bool idle: true
        property bool renew: false
        property bool stopping: false

        function settle(): void {
            if (told.wanted && !told.running) {
                told.renew = false;
                told.running = true;
            } else if (told.running && (!told.wanted || told.renew) && told.idle) {
                told.stopping = true;
                told.running = false;
            }
        }

        who: "near"
        onWantedChanged: Qt.callLater(told.settle)
        onIdleChanged: Qt.callLater(told.settle)
        onExited: { // qmllint disable signal-handler-parameters
            if (told.stopping)
                Qt.callLater(told.settle);
            told.stopping = false;
        }
    }

    // The server of LocalSend: only while this computer is visible or somebody looks
    Told {
        id: server

        wanted: root.loaded && (root.visible !== "nobody" || root.looking)
        idle: !root.jobs.some(root.isOpen)
        command: ["python3", `${root.folder}/nearby.py`, "--visible", root.visible, "--name", root.name, "--folder", root.saveFolder, ...(root.looking ? ["--look"] : [])]
        onHeard: said => root.heard(said)
        onExited: { // qmllint disable signal-handler-parameters
            root.around = [];
            notices.takeBack(root.question?.id ?? "");
            root.question = null;
            root.lose(j => !/^(in-)?bt-/.test(j.id));
        }
    }

    // ---- Files that come by Bluetooth ----

    readonly property bool takesBluetooth: root.stored.takesBluetooth === true
    readonly property string takesBluetoothText: receiver.problem !== "" ? receiver.problem : root.takesBluetooth && !root.bluetoothOn ? Tr.tr("Bluetooth is turned off") : Tr.tr("From paired phones and computers, also without a network. You are asked each time. iPhones cannot send this way")

    function setTakesBluetooth(on: bool): void {
        receiver.problem = "";
        root.save({ takesBluetooth: on });
    }

    function heardBluetooth(said: var): void {
        if (said.event === "error") {
            receiver.problem = root.explain(said.word);
        } else if (said.event !== "ask") {
            root.heard(said);
        } else if (SessionManager.locked) {
            receiver.answer(said.id, "no");
        } else {
            receiver.asks = said.id;
            root.tellQuestion(said, 50000, [["all", Tr.tr("Accept all that follow")]], what => receiver.answer(said.id, what));
        }
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                receiver.answer(receiver.asks, "no");
        }
    }

    Told {
        id: receiver

        readonly property bool allowed: root.loaded && !root.shut && root.bluetoothOn
        property string problem: ""
        property string asks: ""

        function answer(id: string, what: string): void {
            receiver.tell({ do: "answer", id: id, yes: what !== "no", all: what === "all" });
        }

        wanted: receiver.allowed && root.takesBluetooth
        idle: !(receiver.allowed && (pusher.busy || root.jobs.some(j => j.id.startsWith("in-bt-") && j.state === "moving")))
        command: ["python3", `${root.folder}/bluetooth.py`, root.saveFolder]
        onHeard: said => root.heardBluetooth(said)
        stderr: SplitParser {
            onRead: line => console.warn(`near: ${line}`)
        }
        onStarted: receiver.problem = ""
        onExited: { // qmllint disable signal-handler-parameters
            notices.takeBack(receiver.asks);
            root.lose(j => j.id.startsWith("in-bt-"));
        }
    }

    onVisibleChanged: server.tell({ do: "visible", to: root.visible })
    onLookingChanged: {
        server.tell({ do: "look", on: root.looking });
        if (!root.looking)
            root.around = [];
        else
            helper.call(["bluetooth"], said => root.btDevices = said.devices ?? [], null);
    }

    BusWatch {
        service: "org.kde.kdeconnect"
        onReceived: {
            if (root.loaded && !root.lookingAtPhones && (root.shut || root.stored.phone !== true || !root.hasPaired))
                phoneRest.restart();
        }
    }

    Talker {
        id: watcher

        running: root.loaded && !root.shut && (root.lookingAtPhones || (root.stored.phone === true && (root.hasPaired || root.paired.length > 0)))
        command: [Paths.core, "phones"]
        who: "near"
        onHeard: said => {
            if (said.came) {
                root.tellFiles(said.came);
                return;
            }
            root.phones = said;
            const pairedNow = (said.devices ?? []).some(d => d.paired);
            if (pairedNow)
                root.hasPaired = true;
            else if (said.running)
                root.hasPaired = false;
            if (root.phones.running && root.stored.phone === undefined && pairedNow)
                root.save({ phone: true });
            else if (root.phones.running && !root.lookingAtPhones && !pairedNow)
                phoneRest.restart();
        }
        onExited: { // qmllint disable signal-handler-parameters
            // Nobody tells any more what the phones do
            root.phones = ({ installed: root.phones.installed });
        }
    }

    Talker {
        id: camera

        command: ["python3", `${root.folder}/phone.py`, "webcam"]
        stdinEnabled: false
        onHeard: said => {
            root.webcamName = said.webcam ?? "";
            root.error = said.ok ? "" : root.explain(said.error);
        }
    }

    HelperProcess {
        id: pusher

        script: helper.script
    }

    HelperProcess {
        id: helper

        script: `file://${root.folder}/phone.py`
    }

    FileView {
        id: hostFile

        path: "/etc/hostname"
        blockLoading: true
        printErrors: false
    }

    Kept {
        id: kept

        name: "near"
    }

    // For the file manager and other programs: qs ipc call near send "files:[...]"
    IpcHandler {
        target: "near"

        function send(files: string): void {
            const list = Json.read(files.replace(/^files:/, ""), null, "near");
            if (list)
                root.openSend(list);
        }

        function phone(): void {
            root.open("phone");
        }
    }
}
