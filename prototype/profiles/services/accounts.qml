// SPDX-License-Identifier: GPL-3.0-or-later
// The accounts of this computer (accounts.py). Asks only when a page calls refresh().
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text

    // "" not asked yet, "missing" (no AccountsService) or "on"
    property string state: ""
    // [{ uid, name, fullName, email, picture, admin, locked, here }], me among them
    property var users: []
    property var me: null
    readonly property var others: root.users.filter(u => u.uid !== root.me?.uid && !(root.special.guest && u.name === "guest"))
    // Guest and limits: { can, why, guest: is there one, limits: { name: { week, weekend, programs } } }
    property var special: ({ can: false, why: "", guest: false, limits: ({}) })
    readonly property bool guestOffered: root.special.can || root.special.guest
    // The limits being edited; one password at the end, not one for each row. null = nobody's
    property var draft: null
    readonly property var draftRows: [0, 1, 2, 3, 4, 5].map(i => ({ part: i < 3 ? "week" : "weekend", key: ["from", "to", "minutes"][i % 3] }))
    // Automatic sign-in: { can, on, why, disk: the disk asks for a password at the start }
    property var login: ({ can: false, on: false, why: "", disk: false })
    // The camera program, "" without a camera
    property string camera: ""
    // null without a fingerprint reader, else the names of the enrolled fingers
    property var fingers: null
    property int touches: 0
    readonly property bool learning: helper.running === "finger"
    readonly property bool busy: helper.busy && helper.running !== "list" || secretProc.running
    property string error: ""

    // Opens the file dialog of the shell, which answers with chosen(path)
    property var chooser: null
    // Moves and zooms a picture in its round frame: source, zoom, save(done)
    readonly property string cropper: Qt.resolvedUrl("PhotoCrop.qml").toString()

    // A picture to crop: from the file dialog or the camera
    signal chosen(path: string)
    signal pictureChanged

    function refresh(): void {
        helper.call(["list"], said => {
            if (!said.ok) {
                root.error = said.error;
                root.state = "missing";
                return;
            }
            root.users = said.users;
            root.me = said.me;
            root.login = said.login;
            root.camera = said.camera;
            root.fingers = said.fingers;
            root.special = said.special;
            root.state = said.state;
        }, null);
    }

    function change(args: var, done: var): void {
        root.error = "";
        helper.call(args.map(String), said => {
            root.error = said.ok ? "" : said.error;
            root.refresh();
            done?.(said);
        }, null);
    }

    function setName(text: string): void {
        if (root.me)
            root.change(["name", root.me.uid, text], null);
    }

    function setEmail(text: string): void {
        if (root.me)
            root.change(["email", root.me.uid, text], null);
    }

    // file: "" takes the picture away
    function setPicture(file: string): void {
        root.change(["picture", file], () => root.pictureChanged());
    }

    function choosePicture(): void {
        root.chooser?.();
    }

    function takePhoto(): void {
        root.change(["photo", root.camera], said => {
            if (said.ok && said.file)
                root.chosen(said.file);
        });
    }

    function setAdmin(uid: int, on: bool): void {
        root.change(["type", uid, on ? "admin" : "standard"], null);
    }

    function remove(uid: int, files: bool): void {
        root.change(["remove", uid, files ? "delete" : "keep"], null);
    }

    function setLogin(on: bool): void {
        root.change(["login", on ? "on" : "off"], null);
    }

    function setGuest(on: bool): void {
        root.change(["guest", on ? "on" : "off"], null);
    }

    function limited(user: var): bool {
        return Boolean(root.special.limits[user?.name]);
    }

    function limitsOffered(user: var): bool {
        return Boolean(user) && !user.admin && (root.special.can || root.limited(user));
    }

    // week, weekend: { from, to, minutes }, minutes of the day; programs: ids that may be used, null = all
    function editLimits(user: var): void {
        const day = { from: 480, to: 1260, minutes: null };
        const now = root.special.limits[user.name];
        root.draft = JSON.parse(JSON.stringify(Object.assign({ week: day, weekend: day, programs: null }, now, { name: user.name })));
    }

    // key: from, to or minutes. The end stays after the beginning
    function setDraft(part: string, key: string, value: var): void {
        const day = Object.assign({}, root.draft[part], { [key]: value });
        if (day.from >= day.to)
            key === "from" ? day.to = Math.min(1440, day.from + 60) : day.from = Math.max(0, day.to - 60);
        root.draft = Object.assign({}, root.draft, { [part]: day });
    }

    function draftPrograms(ids: var): void {
        root.draft = Object.assign({}, root.draft, { programs: ids });
    }

    // Everything, or a choice that begins with all but terminals and tools of the system. apps: entries of services.apps
    function chooseDraft(on: bool, apps: var): void {
        const kept = apps.filter(a => !["TerminalEmulator", "System", "PackageManager"].some(c => a.categories.includes(c)));
        root.draftPrograms(on ? kept.map(a => root.programId(a)) : null);
    }

    function programId(app: var): string {
        return String(app.id).replace(/\.desktop$/, "");
    }

    // The programs to choose from, by name
    function programChoices(apps: var): var {
        return apps.filter(a => root.programId(a) !== "muda-settings").sort((a, b) => a.name.localeCompare(b.name));
    }

    function draftProgram(id: string, on: bool): void {
        root.draftPrograms(root.draft.programs.filter(p => p !== id).concat(on ? [id] : []));
    }

    // The values of one of draftRows
    function draftValues(key: string): var {
        const hours = Array.from({ length: 25 }, (_, h) => h * 60);
        return key === "from" ? hours.slice(0, -1) : key === "to" ? hours.slice(1) : [null, 30, 60, 90, 120, 180, 240, 300, 360];
    }

    function saveDraft(done: var): void {
        const d = root.draft;
        root.tell(["limits", d.name], { week: d.week, weekend: d.weekend, programs: d.programs }, done);
    }

    function noLimits(name: string, done: var): void {
        root.tell(["limits", name], null, done);
    }

    function hourText(minute: int): string {
        return minute === 1440 ? "24:00" : new Date(2000, 0, 1, Math.floor(minute / 60), minute % 60).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
    }

    function addFinger(name: string): void {
        root.touches = 0;
        root.error = "";
        helper.call(["finger", "add", name], said => {
            root.error = said.ok ? "" : said.error;
            root.refresh();
        }, said => root.touches = said.touches ?? root.touches);
    }

    function removeFinger(name: string): void {
        root.change(["finger", "remove", name], null);
    }

    // done({ ok, error, disk }); disk: why that of the disk is still the old one. The passwords go to stdin of the helper and are not kept
    function changePassword(old: string, next: string, disk: bool, done: var): void {
        root.tell(["password"], { old: old, new: next, disk: disk }, done);
    }

    function add(name: string, fullName: string, password: string, admin: bool, done: var): void {
        root.tell(["add"], { name: name, fullName: fullName, password: password, admin: admin }, done);
    }

    function tell(what: var, data: var, done: var): void {
        if (secretProc.running)
            return;
        secretProc.done = done;
        secretProc.words = JSON.stringify(data) + "\n";
        secretProc.command = ["python3", Qt.resolvedUrl("accounts.py").toString().replace(/^file:\/\//, ""), ...what];
        secretProc.running = true;
    }

    Process {
        id: secretProc

        property string words: ""
        property var done: null

        stdinEnabled: true
        onStarted: {
            write(words);
            words = "";
        }
        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            words = "";
            let said = { ok: false, error: "No answer" };
            try {
                said = JSON.parse(answer.text);
            } catch (e) {}
            root.refresh();
            done?.(said);
            done = null;
        }
    }

    // The wallet has another password than the sign-in: said once, with the way to change it
    Timer {
        interval: 20000
        running: Quickshell.env("PAM_KWALLET5_LOGIN") !== ""
        onTriggered: helper.call(["wallet"], said => notice.running = said.ok && said.locked, null)
    }
    Process {
        id: notice

        command: ["notify-send", "-a", root.tr("Accounts"), "-i", "dialog-password", "-A", `default=${root.tr("Change it")}`, "--", root.tr("Your saved passwords stayed locked"), root.tr("They still have another password than your sign-in. Type that one once more and give them the new one.")]
        stdout: StdioCollector {
            id: pressed
        }
        onExited: { // qmllint disable signal-handler-parameters
            if (pressed.text.trim() === "default")
                Quickshell.execDetached(["busctl", "--user", "call", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "changePassword", "sxs", "kdewallet", "0", "Muda"]);
        }
    }

    HelperProcess {
        id: helper

        script: "accounts.py"
    }
}
