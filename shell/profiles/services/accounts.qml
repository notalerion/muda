// SPDX-License-Identifier: GPL-3.0-or-later
// The accounts of this computer (accounts.py). Asks only when a page calls refresh().
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    // "" not asked yet, "missing" (no AccountsService) or "on"
    property string state: ""
    // [{ uid, name, fullName, email, picture, admin, locked, here }], me among them
    property var clock: null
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
    property bool teaching: false
    readonly property bool learning: helper.running === "finger"
    readonly property bool busy: helper.busy && helper.running !== "list" || secrets.busy
    readonly property bool can: root.state === "on" && !root.busy
    property string error: ""
    readonly property string trouble: root.error ? Tr.tr(root.error) : root.state === "missing" ? Tr.tr("Accounts cannot be changed here: the package accountsservice is missing or does not run.") : ""

    readonly property var fingerNames: ({
            "right-index-finger": Tr.tr("Right index finger"),
            "right-middle-finger": Tr.tr("Right middle finger"),
            "right-thumb": Tr.tr("Right thumb"),
            "left-index-finger": Tr.tr("Left index finger"),
            "left-middle-finger": Tr.tr("Left middle finger"),
            "left-thumb": Tr.tr("Left thumb"),
            "right-ring-finger": Tr.tr("Right ring finger"),
            "right-little-finger": Tr.tr("Right little finger"),
            "left-ring-finger": Tr.tr("Left ring finger"),
            "left-little-finger": Tr.tr("Left little finger")
        })
    readonly property string freeFinger: Object.keys(root.fingerNames).find(f => !(root.fingers ?? []).includes(f)) ?? ""

    // Moves and zooms a picture in its round frame: source, zoom, save(done)
    readonly property string cropper: Qt.resolvedUrl("PhotoCrop.qml").toString()

    // A picture to crop: from the file dialog or the camera
    signal chosen(path: string)
    signal pictureChanged

    function called(user: var): string {
        return user?.fullName || user?.name || "";
    }

    function about(user: var): var {
        return [user.name, user.admin ? Tr.tr("Administrator") : Tr.tr("Local account"), user.here ? Tr.tr("Signed in") : ""].filter(Boolean);
    }

    function pictureOf(user: var): string {
        return Paths.address(user?.picture ?? "");
    }

    // The rule of NAME in accounts.py
    function nameAllowed(name: string): bool {
        return /^[a-z_][a-z0-9_-]{0,30}$/.test(name);
    }

    function nameFrom(fullName: string): string {
        return fullName.trim().split(/\s+/)[0].normalize("NFD").toLowerCase().replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 31);
    }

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
        const name = text.trim();
        if (!root.me || name === "" || name === root.me.fullName)
            return;
        root.me = Object.assign({}, root.me, { fullName: name });
        root.change(["name", root.me.uid, name], null);
    }

    function setEmail(text: string): void {
        if (root.me)
            root.change(["email", root.me.uid, text], null);
    }

    // file: "" takes the picture away
    function setPicture(file: string): void {
        root.change(["picture", file], () => root.pictureChanged());
    }

    // crop: PhotoCrop.qml. A cut that fails leaves the old picture
    function savePicture(crop: var, done: var): void {
        crop.save(file => {
            if (file !== "")
                root.setPicture(file);
            else
                root.error = "This picture cannot be read";
            done();
        });
    }

    function choosePicture(): void {
        FilePick.picture(Tr.tr("Choose a picture"), false, path => root.chosen(path));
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
        return minute === 1440 && !root.clock?.twelve ? "24:00" : root.clock?.time(new Date(2000, 0, 1, 0, minute)) ?? "";
    }

    function addFinger(name: string): void {
        root.touches = 0;
        root.error = "";
        root.teaching = true;
        helper.call(["finger", "add", name], said => {
            root.teaching = false;
            root.error = said.ok ? "" : said.error;
            root.refresh();
        }, said => {
            patience.restart();
            root.touches = said.touches ?? root.touches;
        });
    }

    function stopLearning(): void {
        if (!root.teaching)
            return;
        helper.stop();
        root.teaching = false;
        root.refresh();
    }

    Timer {
        id: patience

        interval: 60000
        running: root.teaching
        onTriggered: {
            root.stopLearning();
            root.error = "Nobody touched the reader";
        }
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                root.stopLearning();
        }
        function onAboutToSleep(): void {
            root.stopLearning();
        }
    }

    function removeFinger(name: string): void {
        root.change(["finger", "remove", name], null);
    }

    // word: { old, new, again, disk }; done({ ok, error, again, disk }); again: that field is the wrong one; disk: why that of the
    // disk is still the old one. The passwords go to stdin of the helper and are not kept
    function changePassword(word: var, done: var): void {
        if (word.new !== word.again)
            return done({ ok: false, again: true, error: Tr.tr("The new passwords are not the same") });
        root.tell(["password"], { old: word.old, new: word.new, disk: word.disk && Boolean(root.login.disk) }, done);
    }

    // person: { name, fullName, password, again, admin }. left: the account is made, this is what did not go with it
    function add(person: var, done: var): void {
        if (person.password !== person.again)
            return done({ ok: false, again: true, error: Tr.tr("The passwords are not the same") });
        root.error = "";
        root.tell(["add"], { name: person.name, fullName: person.fullName.trim(), password: person.password, admin: person.admin }, said => {
            root.error = said.left ?? "";
            done(said);
        });
    }

    function tell(what: var, data: var, done: var): void {
        if (secrets.busy)
            return;
        secrets.call(what, said => {
            root.refresh();
            done?.(said);
        }, null, JSON.stringify(data) + "\n");
    }

    HelperProcess {
        id: secrets

        script: helper.script
    }

    // The wallet has another password than the sign-in: said once, with the way to change it
    Timer {
        interval: 20000
        running: Quickshell.env("PAM_KWALLET5_LOGIN") !== ""
        onTriggered: helper.call(["wallet"], said => {
            if (said.ok && said.locked)
                notices.tell(Tr.tr("Your saved passwords stayed locked"), Tr.tr("They still have another password than your sign-in. Type that one once more and give them the new one."), "dialog-password", {
                    buttons: [["default", Tr.tr("Change it")]],
                    pressed: () => Quickshell.execDetached(["busctl", "--user", "call", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "changePassword", "sxs", "kdewallet", "0", "Muda"])
                });
        }, null)
    }

    Notices {
        id: notices

        app: Tr.tr("Accounts")
    }

    HelperProcess {
        id: helper

        script: "accounts.py"
    }
}
