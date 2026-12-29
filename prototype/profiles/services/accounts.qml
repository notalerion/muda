// SPDX-License-Identifier: GPL-3.0-or-later
// The accounts of this computer (accounts.py). Asks only when a page calls refresh().
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    // "" not asked yet, "missing" (no AccountsService) or "on"
    property string state: ""
    // [{ uid, name, fullName, email, picture, admin, locked, here }], me among them
    property var users: []
    property var me: null
    readonly property var others: root.users.filter(u => u.uid !== root.me?.uid)
    // Automatic sign-in: { can, on, why }
    property var login: ({ can: false, on: false, why: "" })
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

    // done({ ok, error }). The passwords go to stdin of the helper and are not kept
    function changePassword(old: string, next: string, done: var): void {
        root.tell("password", { old: old, new: next }, done);
    }

    function add(name: string, fullName: string, password: string, admin: bool, done: var): void {
        root.tell("add", { name: name, fullName: fullName, password: password, admin: admin }, done);
    }

    function tell(what: string, data: var, done: var): void {
        if (secretProc.running)
            return;
        secretProc.done = done;
        secretProc.words = JSON.stringify(data) + "\n";
        secretProc.command = ["python3", Qt.resolvedUrl("accounts.py").toString().replace(/^file:\/\//, ""), what];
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

    HelperProcess {
        id: helper

        script: "accounts.py"
    }
}
