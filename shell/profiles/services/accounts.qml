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
    property var users: []
    property var me: null
    readonly property var others: root.users.filter(u => u.uid !== root.me?.uid && !(root.special.guest && u.name === "guest"))
    // Guest: { can, why, guest: is there one }
    property var special: ({ can: false, why: "", guest: false })
    readonly property bool guestOffered: root.special.can || root.special.guest
    // Automatic sign-in: { can, on, why, disk: the disk asks for a password at the start }
    property var login: ({ can: false, on: false, why: "", disk: false })
    // The camera program, "" without a camera
    property string camera: ""
    // null without a fingerprint reader, else the names of the enrolled fingers
    property var fingers: null
    property int touches: 0
    // null while no security key is plugged in or taught, else { taught: [{ id, name }], plugged, plug: which one, number: it has one of its own, why }
    property var keys: null
    property bool keyWaits: false
    property bool teaching: false
    property int keyWatchers: 0
    readonly property bool canAddKey: root.can && root.keys?.plugged === 1 && root.keys.why === ""
    readonly property string keyTrouble: !root.keys ? Tr.tr("Plug in the key first") : root.keys.why ? Tr.tr(root.keys.why) : root.keys?.plugged > 1 ? Tr.tr("Plug in only the key that you want to add") : root.keys?.plugged === 0 ? Tr.tr("To add another one, plug it in") : ""
    readonly property string keyWarning: Tr.tr("Anybody can unlock this computer with this key, also when you leave it plugged in. Take it out when you go.")
    readonly property string keyGoing: Tr.tr("Your password stays as it is. Going back to an older restore point can bring this key back.")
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
            root.keys = said.keys;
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

    // user: as the person was shown it; a number can belong to somebody else by now
    function setAdmin(user: var, on: bool): void {
        root.change(["type", user.uid, user.name, on ? "admin" : "standard"], null);
    }

    function remove(user: var, files: bool): void {
        root.change(["remove", user.uid, user.name, files ? "delete" : "keep"], null);
    }

    function setLogin(on: bool): void {
        root.change(["login", on ? "on" : "off"], null);
    }

    function setGuest(on: bool): void {
        root.change(["guest", on ? "on" : "off"], null);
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

    // The page is gone: nobody sees whose finger or key would be learned
    function stopLearning(): void {
        const key = secrets.running === "key";
        if (!key && !root.teaching)
            return;
        if (key)
            secrets.stop();
        if (root.teaching)
            helper.stop();
        root.keyWaits = root.teaching = false;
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

    // number: the key's own, "" when it has none
    function addKey(name: string, number: string, done: var): void {
        if (secrets.busy)
            return;
        secrets.call(["key", "add"], said => {
            root.keyWaits = false;
            root.refresh();
            done(said);
        }, said => root.keyWaits = Boolean(said.touch), JSON.stringify({ name: name.trim(), number: number, plug: root.keys.plug }) + "\n");
    }

    function removeKey(id: string): void {
        root.change(["key", "remove", id], null);
    }

    function keyName(key: var): string {
        return key.name || Tr.tr("Security key");
    }

    // A page that shows the keys says so while it is there
    function watchKeys(on: bool): void {
        root.keyWatchers += on ? 1 : -1;
    }

    PlugWatch {
        kinds: ["hidraw"]
        running: root.keyWatchers > 0
        onChanged: root.refresh()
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
            if (said.ok && root.login.disk)
                notices.tell(Tr.tr("The disk has a password too"), Tr.tr("This computer asks for it at each start, before anybody can sign in. %1 has to know it, or somebody else starts the computer.").arg(root.called(person)), "drive-harddisk-encrypted");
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
