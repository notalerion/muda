// SPDX-License-Identifier: GPL-3.0-or-later
// Phones (modules/near/phone.py, KDE Connect) and sending to near devices (modules/near/nearby.py, LocalSend).
// Nothing runs until the user switches it on: a watcher while phones are on, a server while this computer is
// visible or somebody looks for devices. No polling.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.services

Scope {
    id: root

    // (title, filters, done): a file dialog, if the shell has one
    // Mode "strict" of the security keeps everything shut
    property var security: null
    readonly property bool shut: root.security?.mode === "strict"

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/near`

    // { version, phone, visible, trust, name, folder }
    property var stored: ({})
    property bool loaded: false
    property string error: ""

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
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
                other: Tr.tr("The other device could not take it.")
            })[word] ?? word;
    }

    function size(bytes: real): string {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let n = 0;
        while (bytes >= 1000 && n < 4) {
            bytes /= 1000;
            n += 1;
        }
        return `${n > 0 && bytes < 10 ? bytes.toFixed(1) : Math.round(bytes)} ${units[n]}`;
    }

    // "Send to…" in the right-click menu of the file manager: there until the user takes it out
    property bool menu: false

    onLoadedChanged: {
        menuFile.command = [`${root.folder}/menu`, root.stored.menu === false ? "status" : "on"];
        menuFile.running = true;
    }

    function setMenu(on: bool): void {
        root.save({ menu: on });
        menuFile.command = [`${root.folder}/menu`, on ? "on" : "off"];
        menuFile.running = true;
    }

    Process {
        id: menuFile

        stdout: SplitParser {
            onRead: line => root.menu = line === "on"
        }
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
        root.files = (files ?? []).map(f => String(f)).map(f => f.startsWith("file://") ? decodeURIComponent(f.slice(7)) : f);
        root.text = "";
        root.jobs = root.jobs.filter(j => j.state === "moving" || j.state === "waiting");
        root.open("send");
    }

    function pickFiles(): void {
        NetworkSignIn.pick(Tr.tr("A file to send"), [], f => root.files = [...root.files, String(f)]);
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
    readonly property var devices: root.phones.devices ?? []
    readonly property var paired: root.devices.filter(d => d.paired)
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
        return [d.battery ? (d.battery.charging ? Tr.tr("%1 % · charging") : Tr.tr("%1 %")).arg(d.battery.level) : "", d.signal?.type ?? "", d.notes.length > 0 ? Tr.tr("%1 notifications").arg(d.notes.length) : ""].filter(Boolean).join(" · ") || Tr.tr("Connected");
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
        root.ask([on ? "start" : "stop"], null);
    }

    function ask(args: var, done: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error);
            done?.(said);
        }, null);
    }

    function pair(id: string): void {
        root.ask(["pair", id], null);
    }

    function answerPair(id: string, yes: bool): void {
        root.ask([yes ? "accept" : "refuse", id], null);
    }

    function unpair(id: string): void {
        root.ask(["unpair", id], null);
    }

    function ring(id: string): void {
        root.ask(["ring", id], null);
    }

    function sendClipboard(id: string): void {
        root.ask(["clipboard", id], null);
    }

    function share(id: string, files: var): void {
        root.ask(["share", id, ...files], null);
    }

    function pickShare(id: string): void {
        NetworkSignIn.pick(Tr.tr("A file for the phone"), [], f => root.share(id, [String(f)]));
    }

    function dismiss(id: string, note: string): void {
        root.ask(["dismiss", id, note], null);
    }

    function media(id: string, what: string): void {
        root.ask(["media", id, what], null);
    }

    function allow(id: string, key: string, on: bool): void {
        root.ask(["allow", id, key, on ? "on" : "off"], null);
    }

    function search(): void {
        root.ask(["search"], null);
    }

    function loadQr(): void {
        if (root.qr.length === 0)
            helper.call(["qr"], said => root.qr = said.rows ?? [], null);
    }

    // The storage of the phone in the file manager
    function openFiles(id: string): void {
        root.ask(["files", id], said => {
            if (said.ok && said.places.length > 0)
                Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, said.places[0].path]);
        });
    }

    // An answer never stands on a command line
    function reply(id: string, note: string, words: string): void {
        if (words.trim() === "" || writer.running)
            return;
        root.error = "";
        writer.words = words;
        writer.command = ["python3", `${root.folder}/phone.py`, "reply", id, note];
        writer.running = true;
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
    readonly property bool trust: root.stored.trust === true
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
    // [{ id, name, way, state: waiting | moving | done | error, done, total, files, path, word }]
    property var jobs: []
    // { id, name, type, known, files, size, names, text } or null
    property var question: null
    readonly property var bluetooth: root.window === "send" ? root.btDevices : []
    property var btDevices: []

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

    function setTrust(on: bool): void {
        root.save({ trust: on });
        server.tell({ do: "trust", on: on });
    }

    // Name and folder count from a new start of the server
    function setName(name: string): void {
        root.save({ name: name.trim() });
        root.restart();
        if (root.phoneOn && name.trim() !== "")
            root.ask(["name", name.trim()], null);
    }

    function setFolder(path: string): void {
        root.save({ folder: path });
        root.restart();
    }

    function restart(): void {
        if (!server.running)
            return;
        again.wanted = true;
        server.running = false;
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

    function sendBluetooth(device: var): void {
        if (root.files.length === 0 || pusher.running)
            return;
        pusher.job = { id: `bt-${Date.now()}`, name: device.name, way: "out", state: "waiting", done: 0, total: 1, files: root.files.length };
        root.put(pusher.job);
        pusher.command = ["python3", `${root.folder}/phone.py`, "bluetooth-send", device.id, ...root.files];
        pusher.running = true;
    }

    function cancel(id: string): void {
        if (id.startsWith("bt-"))
            pusher.running = false;
        else
            server.tell({ do: "cancel", id: id });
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
            bell.show(said);
            break;
        case "asked":
            if (root.question?.id === said.id)
                root.question = null;
            bell.hide();
            break;
        case "progress":
            root.put(said);
            break;
        case "done":
            root.put({ id: said.id, name: said.name, way: said.way, state: "done", files: said.files, path: said.path ?? "", folder: said.folder ?? "" });
            if (said.way === "in")
                arrived.show(said);
            break;
        case "text":
            arrived.showText(said);
            break;
        case "error":
            if (said.id === "")
                root.error = root.explain(said.word);
            else
                root.put({ id: said.id, name: said.name, way: said.way, state: "error", word: root.explain(said.word) });
            break;
        }
    }

    function safe(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;");
    }

    Timer {
        id: allFor

        interval: 600000
        onTriggered: root.allUntil = 0
    }

    // The server of LocalSend: only while this computer is visible or somebody looks
    Process {
        id: server

        readonly property bool wanted: root.loaded && (root.visible !== "nobody" || root.looking)

        function tell(wish: var): void {
            if (server.running)
                server.write(JSON.stringify(wish) + "\n");
        }

        onWantedChanged: again.restart()
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.heard(JSON.parse(line));
                } catch (e) {
                    console.warn(`near: ${e}`);
                }
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            root.around = [];
            root.question = null;
            bell.hide();
            for (const j of root.jobs)
                if ((j.state === "moving" || j.state === "waiting") && !j.id.startsWith("bt-"))
                    root.put({ id: j.id, state: "error", word: root.explain("lost") });
            if (again.wanted) {
                again.wanted = false;
                again.restart();
            }
        }
    }

    readonly property bool moving: root.jobs.some(j => j.state === "moving" || j.state === "waiting")
    onMovingChanged: again.restart()
    onVisibleChanged: server.tell({ do: "visible", to: root.visible })
    onLookingChanged: {
        server.tell({ do: "look", on: root.looking });
        if (!root.looking)
            root.around = [];
        else
            helper.call(["bluetooth"], said => root.btDevices = said.devices ?? [], null);
    }

    // Starts and stops the server; a transfer on its way is not cut off by closing the window
    Timer {
        id: again

        property bool wanted: false

        interval: 50
        onTriggered: {
            if (server.wanted && !server.running) {
                server.command = ["python3", `${root.folder}/nearby.py`, "--visible", root.visible, "--name", root.name, "--folder", root.saveFolder, ...(root.looking ? ["--look"] : []), ...(root.trust ? ["--trust"] : [])];
                server.running = true;
            } else if (!server.wanted && server.running && !root.moving) {
                server.running = false;
            }
        }
    }

    Process {
        id: watcher

        running: root.loaded && !root.shut && (root.stored.phone === true || root.holders > 0 || root.window === "phone")
        command: ["python3", `${root.folder}/phone.py`, "watch"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const said = JSON.parse(line);
                    if (said.came) {
                        arrived.show(said.came);
                        return;
                    }
                    root.phones = said;
                } catch (e) {
                    console.warn(`near: ${e}`);
                }
                // It ran before Muda knew of it: the user already has it on
                if (root.phones.running && root.stored.phone === undefined)
                    root.save({ phone: true });
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            // Nobody tells any more what the phones do
            root.phones = ({ installed: root.phones.installed });
        }
    }

    Process {
        id: writer

        property string words: ""

        stdinEnabled: true
        onStarted: {
            write(words);
            words = "";
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                const said = JSON.parse(line);
                root.error = said.ok ? "" : root.explain(said.error);
            }
        }
        onExited: stdinEnabled = true // qmllint disable signal-handler-parameters
    }

    Process {
        id: camera

        command: ["python3", `${root.folder}/phone.py`, "webcam"]
        stdout: SplitParser {
            onRead: line => {
                if (!line.startsWith("{"))
                    return;
                const said = JSON.parse(line);
                root.webcamName = said.webcam ?? "";
                root.error = said.ok ? "" : root.explain(said.error);
            }
        }
    }

    Process {
        id: pusher

        property var job: null
        property string word: ""

        stdout: SplitParser {
            onRead: line => {
                const said = JSON.parse(line);
                pusher.word = said.ok ? "" : root.explain(said.error);
                if (said.part !== undefined)
                    root.put({ id: pusher.job.id, state: "moving", done: said.part, total: 1 });
            }
        }
        onExited: code => root.put(code === 0 ? { id: pusher.job.id, state: "done" } : { id: pusher.job.id, state: "error", word: pusher.word }) // qmllint disable signal-handler-parameters
    }

    // The question, also when no window is open
    Process {
        id: bell

        property string number: ""
        property string about: ""

        function show(q: var): void {
            bell.running = false;
            bell.number = "";
            bell.about = q.id;
            bell.command = ["notify-send", "-p", "-a", Tr.tr("Nearby"), "-u", "critical", "-t", "120000", "-i", "document-send", "-A", `yes=${Tr.tr("Accept")}`, ...(q.known ? [] : ["-A", `known=${Tr.tr("Accept and remember")}`]), "-A", `no=${Tr.tr("Decline")}`, "--", root.safe(root.questionTitle(q)), root.safe(root.questionText(q))];
            bell.running = true;
        }

        function hide(): void {
            if (bell.running && /^\d+$/.test(bell.number))
                Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "CloseNotification", "u", bell.number]);
            bell.about = "";
        }

        stdout: SplitParser {
            onRead: line => {
                if (/^\d+$/.test(line))
                    bell.number = line;
                else if (root.question && root.question.id === bell.about)
                    root.answer(line !== "no", line === "known");
            }
        }
    }

    Process {
        id: arrived

        property string path: ""
        property string words: ""

        function show(said: var): void {
            arrived.running = false;
            arrived.words = "";
            arrived.path = said.files === 1 ? said.path : said.folder;
            const file = said.path.split("/").pop();
            // What starts a program is only shown in its folder
            const opens = said.files === 1 && /\.(jpe?g|png|gif|webp|heic|avif|bmp|mp4|mkv|webm|mov|mp3|m4a|flac|ogg|opus|wav|pdf|txt|md|docx|xlsx|pptx|odt|ods|odp|epub)$/i.test(file);
            arrived.command = ["notify-send", "-a", Tr.tr("Nearby"), "-i", "folder-download", ...(opens ? ["-A", `open=${Tr.tr("Open")}`] : []), "-A", `show=${Tr.tr("Show in folder")}`, "--", root.safe(said.files === 1 ? Tr.tr("%1 has arrived").arg(file) : Tr.tr("%1 files have arrived").arg(said.files)), root.safe(Tr.tr("From %1").arg(said.name))];
            arrived.running = true;
        }

        function showText(said: var): void {
            arrived.running = false;
            arrived.words = said.text;
            arrived.command = ["notify-send", "-a", Tr.tr("Nearby"), "-i", "edit-paste", "-A", `copy=${Tr.tr("Copy")}`, "--", root.safe(Tr.tr("Text from %1").arg(said.name)), root.safe(said.text.slice(0, 300))];
            arrived.running = true;
        }

        stdout: SplitParser {
            onRead: line => {
                if (line === "copy")
                    Quickshell.clipboardText = arrived.words;
                else if (line === "open")
                    Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, arrived.path]);
                else if (line === "show")
                    Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, "--select", arrived.path]);
            }
        }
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

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/near.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object")
                    root.stored = read;
            } catch (e) {}
            root.loaded = true;
            if (root.stored.phone === true && !root.shut)
                helper.call(["start"], null, null);
        }
        onLoadFailed: root.loaded = true
    }

    // For the file manager and other programs: qs ipc call near send "files:[...]"
    IpcHandler {
        target: "near"

        function send(files: string): void {
            try {
                root.openSend(JSON.parse(files.replace(/^files:/, "")));
            } catch (e) {
                console.warn(`near: ${e}`);
            }
        }

        function phone(): void {
            root.open("phone");
        }
    }
}
