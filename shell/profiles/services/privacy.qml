// SPDX-License-Identifier: GPL-3.0-or-later
// Opened files, camera, microphone and screen, saved passwords, for the settings pages: read when a page asks.
// Which program recorded last is written down when PipeWire tells of a new recording, or a camera is opened or closed
// (events, no polling).
// A saved password is read only after the user's own, is kept here for 15 seconds and nowhere else.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.Pipewire
import Caelestia.I18n
import qs.modules.nexus
import qs.utils

Scope {
    id: root

    // The folder with the PAM file "passwd"; without it no password can be checked and none is shown
    property string pamDir: ""

    // { on, days, count }
    property var recent: ({ on: true, days: -1, count: 0 })
    // { portal, off: { camera, microphone }, camera, microphone, screen }
    property var access: ({ portal: true, off: {}, camera: [], microphone: [], screen: [] })
    // "camera", "microphone" or "screen": whose page is open
    property string opened: "camera"
    // [{ kind, app, binary, loopback }] now, and { kind: { app: { binary, last } } } before
    property var using: []
    readonly property alias history: kept.stored
    // Our own recorder runs: the bars show that already
    property bool ownRecording: false
    property var nameOf: app => app
    // For the signs in the bars, "" while nobody uses it. The screen has its own mark: services.capture.marks
    readonly property var inUse: ({
            camera: root.said("camera", Tr.tr("%1 is using your camera"), Tr.tr("%1 are using your camera")),
            microphone: root.said("microphone", Tr.tr("%1 is using your microphone"), Tr.tr("%1 are using your microphone"))
        })

    // null: not read. [{ id, label, user, where, changed }]
    property var secrets: null
    property bool locked: false
    property bool noKeyring: false
    // The one that can be read now
    property string shownId: ""
    property string shownText: ""
    readonly property bool checking: pam.active || reader.busy
    readonly property bool busy: helper.busy
    property string error: ""

    // ---- Opened files ----

    function takeRecent(said: var): void {
        root.error = said.ok ? "" : said.error;
        if (said.ok)
            root.recent = said;
    }

    function loadRecent(): void {
        helper.call(["recent"], root.takeRecent, null);
    }

    function setRecent(on: bool): void {
        helper.call(["recent-on", on ? "on" : "off"], root.takeRecent, null);
    }

    function setRecentDays(days: int): void {
        helper.call(["recent-days", String(days)], root.takeRecent, null);
    }

    function clearRecent(): void {
        helper.call(["recent-clear"], root.takeRecent, null);
    }

    // ---- Camera, microphone, screen ----

    function takeAccess(said: var): void {
        root.error = said.ok ? "" : said.error;
        if (said.ok)
            root.access = said;
    }

    function loadAccess(): void {
        helper.call(["access"], root.takeAccess, null);
        root.look(true);
    }

    // One answer for all of it, as the first start asks
    readonly property string level: !root.recent.on ? "strict" : root.recent.days > 0 && root.recent.days <= 30 ? "balanced" : "open"

    function setLevel(level: string): void {
        root.setRecent(level !== "strict");
        if (level !== "strict")
            root.setRecentDays(level === "balanced" ? 30 : -1);
        for (const kind of ["camera", "microphone"])
            root.setOff(kind, level === "strict");
    }

    function setOff(kind: string, off: bool): void {
        helper.call(["off", kind, off ? "on" : "off"], root.takeAccess, null);
    }

    function setAllowed(kind: string, app: string, on: bool): void {
        helper.call(["allow", kind, app, on ? "on" : "off"], root.takeAccess, null);
    }

    function forgetScreen(app: string): void {
        helper.call(["forget-screen", app], root.takeAccess, null);
    }

    // Programs of one kind, the newest first: [{ app, binary, now, last }]
    function users(kind: string): var {
        const now = root.using.filter(u => u.kind === kind);
        const old = root.history[kind] ?? {};
        return [...now.map(u => ({ app: u.app, binary: u.binary, now: true, stops: u.direct ? "" : u.program, last: Date.now() })), ...Object.keys(old).filter(a => !now.some(u => u.app === a)).map(a => ({ app: a, binary: old[a].binary, now: false, last: old[a].last })).sort((a, b) => b.last - a.last)];
    }

    function said(kind: string, one: string, several: string): string {
        const others = root.using.filter(u => u.kind === kind && !(root.ownRecording && (u.loopback || [u.app, u.binary].includes("gpu-screen-recorder"))));
        const names = [...new Set(others.map(u => u.app === "" ? Tr.tr("An app") : root.nameOf(u.app)))];
        return names.length === 0 ? "" : (names.length === 1 ? one : several).arg(names.join(", "));
    }

    function openAccess(kind: string): void {
        root.opened = kind;
        WindowFactory.openPage("app-access");
    }

    function look(aloud = false): void {
        helper.call(["using"], said => {
            if (aloud && !said.heard)
                root.error = Tr.tr("Which programs use it now cannot be read: PipeWire does not answer.");
            if (!said.ok)
                return;
            root.using = said.now;
            if (said.now.length === 0)
                return;
            const all = {};
            for (const u of said.now)
                all[u.kind] = Object.assign({}, all[u.kind] ?? root.history[u.kind], { [u.app]: { binary: u.binary, last: Date.now() } });
            kept.change(all);
        }, null);
    }

    function clearHistory(): void {
        kept.put({});
    }

    readonly property int recordings: Pipewire.nodes.values.filter(n => n.isStream && n.type !== PwNodeType.AudioOutStream).length

    onRecordingsChanged: root.lookSoon()

    function lookSoon(): void {
        soon.restart();
    }

    // The connections of a new recording come a moment after it
    Timer {
        id: soon

        interval: 1500
        onTriggered: root.look()
    }

    // ---- Saved passwords ----

    function takeSecrets(said: var): void {
        root.noKeyring = !said.ok && said.error === "missing";
        root.error = said.ok || root.noKeyring ? "" : said.error;
        if (said.ok) {
            root.secrets = said.items;
            root.locked = said.locked;
        }
    }

    function loadSecrets(): void {
        helper.call(["secrets"], root.takeSecrets, null);
    }

    function unlock(): void {
        helper.call(["unlock"], root.takeSecrets, null);
    }

    function removeSecret(id: string): void {
        root.hide();
        helper.call(["secret-remove", id], root.takeSecrets, null);
    }

    function hide(): void {
        hiding.stop();
        pam.wanted = "";
        pam.buffer = "";
        if (pam.active)
            pam.abort();
        reader.stop();
        root.shownId = "";
        root.shownText = "";
    }

    function copyMarked(words: string): void {
        if (words === "" || copier.running)
            return;
        copier.words = words;
        copier.stdinEnabled = true;
        copier.running = true;
    }

    Process {
        id: copier

        property string words: ""

        command: ["wl-copy", "--sensitive", "--type", "text/plain;charset=utf-8"]
        onStarted: {
            write(words);
            words = "";
            stdinEnabled = false;
        }
    }

    // The user's password first, then the secret for 15 seconds
    function reveal(id: string, password: string): void {
        if (root.checking)
            return;
        root.hide();
        if (root.pamDir === "") {
            root.error = Tr.tr("Your password cannot be checked here.");
            return;
        }
        root.error = "";
        pam.wanted = id;
        pam.buffer = password;
        if (!pam.start())
            pam.buffer = "";
    }

    PamContext {
        id: pam

        property string wanted: ""
        property string buffer: ""

        config: "passwd"
        configDirectory: root.pamDir

        onResponseRequiredChanged: {
            if (!responseRequired)
                return;
            respond(buffer);
            buffer = "";
        }
        onCompleted: result => {
            buffer = "";
            const id = wanted;
            if (id === "")
                return;
            if (result === PamResult.Success) {
                reader.call(["secret", id], said => root.show(id, said), null);
            } else {
                root.error = result === PamResult.MaxTries ? Tr.tr("Too many wrong passwords. Wait a while.") : Tr.tr("The password is incorrect.");
            }
        }
    }

    function show(id: string, said: var): void {
        if (!said.ok) {
            root.error = ({
                    missing: Tr.tr("No program that keeps passwords is running."),
                    locked: Tr.tr("The keyring is still locked."),
                    binary: Tr.tr("This entry holds data, not a text.")
                })[said.error] ?? said.error;
            return;
        }
        root.shownText = said.secret;
        root.shownId = id;
        hiding.restart();
    }

    HelperProcess {
        id: reader

        script: helper.script
    }

    Timer {
        id: hiding

        interval: 15000
        onTriggered: root.hide()
    }

    HelperProcess {
        id: helper

        script: "privacy.py"
    }

    Kept {
        id: kept

        name: "recordings"
    }
}
